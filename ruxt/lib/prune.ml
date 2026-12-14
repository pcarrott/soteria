open Charon
open Soteria_rust_lib
module Typed = Svalue.Typed

module type State =
    module type of State.Tree_state.Make (Tree_borrows.Concrete.Make)

module Make (State : State) = struct
  (** {2 Reachability} *)

  (* The location variables of a block, and the variables it points to *)
  let iter_vars syn =
    let ins, outs = State.ins_outs syn in
    let iter_vars_l l =
      Iter.of_list l |> Iter.flat_map State.StateKey.Svalue.iter_vars
    in
    let is_loc (_, ty) = [%matches? Soteria.Bv_values.Svalue.TLoc _] ty in
    let ins = Iter.persistent_lazy (iter_vars_l ins) in
    ( Iter.filter is_loc ins,
      Iter.append (Iter.filter (Fun.negate is_loc) ins) (iter_vars_l outs) )

  (* The variables a block points to: the size of a decayed allocation does not
     point anywhere *)
  let pointed_vars syn =
    match syn with
    | State.Ser_pointers (Sptr.DecayMap.Ser_decays (_, { address; _ })) ->
        Typed.Svalue.iter_vars address
    | _ -> snd (iter_vars syn)

  (* Whether a location variable of a block satisfies [p] *)
  let reaches p syn =
    let locs, _ = iter_vars syn in
    Iter.exists (fun (x, _) -> p x) locs

  module Var_graph = struct
    include Soteria.Soteria_std.Graph.Make_in_place (Typed.Svalue.Var)

    (* For each equality [e1 = e2] in the path condition, we add a double edge
       from all variables of [e1] to all variables of [e2] *)
    let add_pc_edges graph pcs =
      ListLabels.iter pcs ~f:(fun v ->
          match Typed.Svalue.kind v with
          | Binop (Eq, el, er) ->
              (* We make the second iterator peristent to avoid going over the
                 structure too many times if there are many *)
              let r_iter = Iter.persistent_lazy @@ Typed.Svalue.iter_vars er in
              let product = Iter.product (Typed.Svalue.iter_vars el) r_iter in
              product (fun ((x, _), (y, _)) -> add_double_edge graph x y)
          | _ -> ())
  end

  module Var_hashset = Var_graph.Node_set

  (* For each block $l -> B in the post state, we add a single-sided arrow from
     the location variables in $l to all variables contained in B.

     For each decayed pointer $l -> i, we add a double edge from the location
     variables in $l to all variables in i. *)
  let add_block_edges graph spatial =
    ListLabels.iter spatial ~f:(fun syn ->
        let locs, _ = iter_vars syn in
        let outs = pointed_vars syn in
        let add_edge =
          match syn with
          | State.Ser_heap _ | State.Ser_opaques _ -> Var_graph.add_edge graph
          | State.Ser_pointers _ -> Var_graph.add_double_edge graph
        in
        Iter.product locs (Iter.persistent_lazy outs) (fun ((x, _), (y, _)) ->
            add_edge x y))

  (* The reachability graph of variables, following path condition equalities
     and the contents of the blocks of the post state. *)
  let var_graph ~spatial ~pcs =
    let graph = Var_graph.with_node_capacity 0 in
    Var_graph.add_pc_edges graph pcs;
    add_block_edges graph spatial;
    graph

  (* The variables reachable in [graph] from [vars] *)
  let reachable_vars graph vars =
    let init_reachable = Var_hashset.with_capacity 0 in
    vars (fun (x, _) -> Var_hashset.add init_reachable x);
    Var_graph.reachable_from graph init_reachable

  (* The variables of the layouts of the type variables in the post state *)
  let iter_layout_vars spatial f =
    ListLabels.iter spatial ~f:(function
      | State.Ser_pointers (Sptr.DecayMap.Ser_layouts (_, size)) ->
          Typed.Svalue.iter_vars size f
      | _ -> ())

  (** {2 Leaks} *)

  type leaks = {
    sized : Types.type_var_id list;
        (** The type variables that may not be zero-sized *)
    reachable : Var_hashset.t;
        (** The variables reachable from the value of the summary *)
    forgotten : Var_hashset.t;
        (** The variables reachable from a forgotten value *)
  }

  (* An owned value of a type variable in [sized], which may not be zero-sized,
     keeps its identity in memory: it is leaked when none of its variables is
     reachable, from the value of the summary or from a forgotten value. *)
  let is_opaque_leak leaks owned =
    let reached (x, _) =
      Var_hashset.mem leaks.reachable x || Var_hashset.mem leaks.forgotten x
    in
    List.exists
      (fun v ->
        let vars = Typed.Svalue.iter_vars v in
        (not (Iter.is_empty vars)) && not (Iter.exists reached vars))
      owned

  (* A block of the post state that is unreachable but still alive on the heap
     is leaked, unless it is reachable from a forgotten value, whose drop may
     have freed it. Owned values of a type variable are leaked when they are
     unreachable. *)
  let is_leak leaks (syn : State.syn) =
    match syn with
    | State.Ser_opaques (id, (owned, _)) ->
        List.exists (Types.TypeVarId.equal_id id) leaks.sized
        && is_opaque_leak leaks owned
    | State.Ser_heap (_, block) ->
        State.Freeable_block_with_meta.is_leakable block
        && (not (reaches (Var_hashset.mem leaks.reachable) syn))
        && not (reaches (Var_hashset.mem leaks.forgotten) syn)
    | State.Ser_pointers _ -> false

  (** {2 Pruning} *)

  (* The values of the type variable [id] that are still reachable. An
     unreachable value can never be used again: a dropped one is forgotten, an
     owned one that only a forgotten value reaches is forgotten with it, and an
     owned one of a zero-sized type variable, whose identity is lost, stands for
     any value of its type variable. With [check_leaks], a leaked one, which is
     reported, is forgotten. *)
  let reachable_opaques ~check_leaks leaks id (owned, dropped) =
    let reached_from set v =
      Iter.exists
        (fun (x, _) -> Var_hashset.mem set x)
        (Typed.Svalue.iter_vars v)
    in
    let zero_sized =
      not (List.exists (Types.TypeVarId.equal_id id) leaks.sized)
    in
    let owned =
      ListLabels.filter_map owned ~f:(fun v ->
          if reached_from leaks.reachable v then Some v
          else if reached_from leaks.forgotten v then None
          else if zero_sized then Some Typed.(Expr.of_value (Adt.mk_poly id))
          else if check_leaks && not (Iter.is_empty (Typed.Svalue.iter_vars v))
          then None
          else Some v)
    in
    let reached v =
      reached_from leaks.reachable v || reached_from leaks.forgotten v
    in
    (owned, List.filter reached dropped)

  (* The owned values in [spatial] of the type variables in [sized] that [ty]
     does not mention *)
  let free_tvar_opaques ~sized (ty : Types.ty) (spatial : State.syn list) =
    List.filter
      (function
        | State.Ser_opaques (id, (owned, _)) ->
            List.exists (Types.TypeVarId.equal_id id) sized
            && not (List.is_empty owned || Types.mentions id ty)
        | Ser_heap _ | Ser_pointers _ -> false)
      spatial

  (** The leaks of a post state *)
  type leak =
    | Forgotten
        (** Unreachable values are leaked: the pruned post state forgets them *)
    | Held
        (** Owned values of type variables that the type of the summary does not
            mention are leaked: no summary can hold them *)
    | Unwitnessable
        (** The leaked values are values of type variables that are also held
            without identity: a witness cannot show the leak *)

  (* Whether the leak of the blocks [leaked] of the post state [spatial] is
     unwitnessable: they only hold values of type variables that the value [ret]
     or [spatial] hold without identity. Such a value is read from bytes that no
     value of its type variable wrote, and a witness that drops it cannot tell
     which value of the type variable its drop stands for. *)
  let unwitnessable ~ret ~spatial leaked =
    let exprs =
      ret
      :: List.concat_map
           (fun syn ->
             let ins, outs = State.ins_outs syn in
             ins @ outs)
           spatial
    in
    let without_identity id =
      ListLabels.exists exprs ~f:(fun e ->
          Typed.(Adt.exists_poly (Types.TypeVarId.equal_id id) (type_ e)))
    in
    let unwitnessable = function
      | State.Ser_opaques (id, _) -> without_identity id
      | State.Ser_heap _ | State.Ser_pointers _ -> false
    in
    List.for_all unwitnessable leaked

  (* The number of owned values of each type variable of [sized] that are not
     leaked: those reachable from a forgotten value, or from the value of the
     summary, of type [ty], when [ty] mentions their type variable. A witness
     that keeps the value of the summary, and forgets the forgotten values, ends
     with exactly these values live. *)
  let live_opaques leaks ~ty spatial =
    let reached_from set v =
      Iter.exists
        (fun (x, _) -> Var_hashset.mem set x)
        (Typed.Svalue.iter_vars v)
    in
    ListLabels.filter_map spatial ~f:(function
      | State.Ser_opaques (id, (owned, _))
        when List.exists (Types.TypeVarId.equal_id id) leaks.sized ->
          let live v =
            (not (Iter.is_empty (Typed.Svalue.iter_vars v)))
            && (reached_from leaks.forgotten v
               || (Types.mentions id ty && reached_from leaks.reachable v))
          in
          Some (id, List.length (List.filter live owned))
      | _ -> None)

  (* Keeps only the blocks of the post state whose location is reachable. *)
  let reachable_blocks ~check_leaks leaks spatial =
    ListLabels.filter_map spatial ~f:(fun syn ->
        match syn with
        | State.Ser_opaques (id, opaques) ->
            let opaques = reachable_opaques ~check_leaks leaks id opaques in
            Some (State.Ser_opaques (id, opaques))
        | Ser_pointers (Sptr.DecayMap.Ser_layouts _) -> Some syn
        | _ when reaches (Var_hashset.mem leaks.reachable) syn -> Some syn
        | _ -> None)

  (* The location of each block of the post state. *)
  let locs_of_spatial spatial =
    ListLabels.fold_left spatial ~init:[] ~f:(fun acc -> function
      | State.Ser_heap (loc, _) when not (List.mem loc acc) -> loc :: acc
      | State.Ser_heap _ | State.Ser_pointers _ | State.Ser_opaques _ -> acc)

  (* The location variable [sv], if it is one *)
  let as_loc_var sv =
    match Typed.Svalue.kind sv with
    | Var x
      when Iter.exists
             (fun (_, ty) -> [%matches? Soteria.Bv_values.Svalue.TLoc _] ty)
             (Typed.Svalue.iter_vars sv) ->
        Some x
    | _ -> None

  (* The values that [v] states to be pairwise distinct, if it is a [distinct]
     or a disequality *)
  let diseq_elems v =
    match Typed.Svalue.kind v with
    | Nop (Distinct, l) -> Some l
    | Unop (Not, e) -> (
        match Typed.Svalue.kind e with
        | Binop (Eq, l, r) -> Some [ l; r ]
        | _ -> None)
    | _ -> None

  (* The unreachable location variables of [pcs] that do not occur in [spatial]
     and only occur in [pcs] as elements of [distinct] atoms and disequalities.
     Such a variable can always be given an address distinct from all others, so
     removing it from these atoms eliminates its existential exactly. *)
  let droppable_locs ~reachable ~pcs ~spatial =
    let candidates = Var_hashset.with_capacity 0 in
    let blocked = Var_hashset.with_capacity 0 in
    let block sv =
      Typed.Svalue.iter_vars sv (fun (x, _) -> Var_hashset.add blocked x)
    in
    ListLabels.iter spatial ~f:(fun syn ->
        let locs, outs = iter_vars syn in
        Iter.append locs outs (fun (x, _) -> Var_hashset.add blocked x));
    ListLabels.iter pcs ~f:(fun v ->
        match diseq_elems v with
        | Some l ->
            ListLabels.iter l ~f:(fun sv ->
                match as_loc_var sv with
                | Some x when not (Var_hashset.mem reachable x) ->
                    Var_hashset.add candidates x
                | _ -> block sv)
        | None -> block v);
    fun sv ->
      match as_loc_var sv with
      | Some x ->
          Var_hashset.mem candidates x && not (Var_hashset.mem blocked x)
      | None -> false

  (* [pcs] with the droppable location variables projected away from its
     [distinct] atoms and disequalities *)
  let project_droppable droppable pcs =
    ListLabels.filter_map pcs ~f:(fun v ->
        match Typed.Svalue.kind v with
        | Nop (Distinct, l) -> (
            let l' = List.filter (Fun.negate droppable) l in
            match l' with
            | [] | [ _ ] -> None
            | _ when List.compare_lengths l l' = 0 -> Some v
            | _ -> Some (Typed.Svalue.Bool.distinct l'))
        | Unop (Not, e) -> (
            match Typed.Svalue.kind e with
            | Binop (Eq, l, r) when droppable l || droppable r -> None
            | _ -> Some v)
        | _ -> Some v)

  (* The variables that share a connected component of [pcs] with [seeds], where
     two atoms are connected when they share a variable *)
  let relevant_vars ~seeds pcs =
    let graph = Var_graph.with_node_capacity 0 in
    ListLabels.iter pcs ~f:(fun v ->
        let vars = Typed.Svalue.iter_vars v in
        match Iter.head vars with
        | Some (x, _) ->
            vars (fun (y, _) -> Var_graph.add_double_edge graph x y)
        | None -> ());
    Var_graph.reachable_from graph seeds

  (* The projection of [pcs] on the reachable variables and those of the values
     of the witness [witness], which are instantiated from a model of [pcs]: the
     droppable location variables are projected away first, then the atoms of
     the connected components without such a variable are dropped, which is
     exact as [pcs] is satisfiable. The [distinct] atoms that the single
     distinct assertion over [locs] subsumes are dropped too. *)
  let relevant_pcs ~reachable ~witness ~spatial ~locs pcs =
    let droppable = droppable_locs ~reachable ~pcs ~spatial in
    let pcs = project_droppable droppable pcs in
    let seeds = Var_hashset.copy reachable in
    Var_hashset.add_iter seeds
      Iter.(Witness.iter_values witness >>= Typed.Svalue.iter_vars |> map fst);
    let relevant = relevant_vars ~seeds pcs in
    ListLabels.filter pcs ~f:(fun v ->
        Iter.exists
          (fun (var, _) -> Var_hashset.mem relevant var)
          (Typed.Svalue.iter_vars v)
        &&
        match Typed.Svalue.kind v with
        | Nop (Distinct, l) -> not (List.for_all (fun sv -> List.mem sv locs) l)
        | _ -> true)

  (* The pure part of the summary: the relevant path condition atoms, preceded
     by a single assertion stating that all locations are distinct. *)
  let pure_of_pcs ~reachable ~witness ~spatial pcs =
    let locs = locs_of_spatial spatial in
    let filtered = relevant_pcs ~reachable ~witness ~spatial ~locs pcs in
    let distinct = Typed.Svalue.Bool.distinct locs in
    match Typed.Svalue.Bool.to_bool distinct with
    | Some true -> filtered
    | _ -> distinct :: filtered

  (* Prunes the post state [spatial] and the path condition [pcs] of a summary
     whose value is [ret], keeping only what is reachable from [ret], and the
     constraints on the values of its witness [witness]; if [check_leaks], also
     returns the leak of the post state, for a summary of type [ty], if any,
     with the [live_opaques] of a witness of the leak. *)
  let prune ~(check_leaks : bool) ~(ty : Types.ty)
      ~(sized : Types.type_var_id list) ~(ret : Typed.Expr.t)
      ~(forgotten : Typed.Expr.t list) ~(witness : Witness.syn)
      ~(pcs : Typed.Expr.t list) (spatial : State.syn list) :
      State.syn list
      * Typed.Expr.t list
      * (leak * (Types.type_var_id * int) list) option =
    let from_graph = reachable_vars @@ var_graph ~spatial ~pcs in
    let reachable =
      from_graph Iter.(Typed.Svalue.iter_vars ret <+> iter_layout_vars spatial)
    in
    let forgotten =
      from_graph Iter.(of_list forgotten >>= Typed.Svalue.iter_vars)
    in
    let leaks = { sized; reachable; forgotten } in
    let pruned = reachable_blocks ~check_leaks leaks spatial in
    let pure = pure_of_pcs ~reachable ~witness ~spatial:pruned pcs in
    let leak =
      if not check_leaks then None
      else
        let leaked = List.filter (is_leak leaks) spatial in
        let held = free_tvar_opaques ~sized ty pruned in
        let live = live_opaques leaks ~ty spatial in
        if List.is_empty leaked && List.is_empty held then None
        else if unwitnessable ~ret ~spatial (leaked @ held) then
          Some (Unwitnessable, live)
        else if List.is_empty held then Some (Forgotten, live)
        else Some (Held, live)
    in
    (pruned, pure, leak)
end
