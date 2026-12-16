open Charon
module Config_ = Config
open Soteria.Soteria_std
open Syntaxes.FunctionWrap
open Soteria_rust_lib
module Config = Config_
module Typed = Witness.Typed
module Value = Witness.Value

module State = struct
  include State.Tree_state.Make (Tree_borrows.Concrete.Make)

  let rename_tvars f : syn -> syn =
    let mem_val : Tree_block.MemVal.syn -> Tree_block.MemVal.syn = function
      | SScalar v -> SScalar (Typed.rename_tvars f v)
      | SAggregate (v, ty) ->
          SAggregate (Typed.rename_tvars f v, Types.map_ty f ty)
      | v -> v
    in
    let block : Tree_block.syn -> Tree_block.syn = function
      | MemVal m -> MemVal { m with v = mem_val m.v }
      | Bound _ as b -> b
    in
    function
    | Ser_opaques (id, (owned, dropped)) ->
        Ser_opaques
          ( f id,
            ( List.map (Typed.rename_tvars f) owned,
              List.map (Typed.rename_tvars f) dropped ) )
    | Ser_pointers (Sptr.DecayMap.Ser_layouts (id, size)) ->
        Ser_pointers (Sptr.DecayMap.Ser_layouts (f id, size))
    | Ser_heap (loc, ({ node = Alive (Ser_block b); _ } as heap)) ->
        Ser_heap (loc, { heap with node = Alive (Ser_block (block b)) })
    | syn -> syn

  let opaque_syn id v = Ser_opaques (id, ([ v ], []))

  let is_static : syn -> bool = function
    | Ser_heap (_, { info = Some { kind = Static _; _ }; _ }) -> true
    | _ -> false

  (* The layouts of the type variables in the heap state [st] *)
  let layouts st =
    Sptr.DecayMap.get_layouts (of_opt st).pointers
    |> Layout.Ctx.of_opt
    |> Layout.Ctx.syntactic_bindings
    |> List.of_seq

  (* The type variables whose layout in the heap state [st] may not be
     zero-sized on the current path *)
  let sized_ty_vars st : Types.type_var_id list Rustsymex.t =
    let open Typed.Infix in
    Rustsymex.fold_list ~init:[] (layouts st) ~f:(fun acc (id, size) ->
        Rustsymex.map
          (fun zero -> if zero then acc else id :: acc)
          (Rustsymex.assert_ (size ==@ Typed.Syntax.Usize.(0s))))
end

module Prune = Prune.Make (State)
module Logic = Logic.Make (State)

type t = {
  ret : Value.syn;
  asrt : State.syn Logic.Asrt.t;
  witness : Witness.syn;
}

let pp fmt = function
  | { ret; asrt; witness } ->
      Fmt.pf fmt "{\n ret = %a;\n asrt = %a;\n witness = %a\n}" Value.pp_syn ret
        (Logic.Asrt.pp State.pp_syn)
        asrt Witness.pp_syn witness

let nondet (ty : Types.ty) : t list =
  Rustsymex.run ~stats:Caller ~mode:UX @@ Value.nondet ty
  |> ListLabels.map ~f:(function ret, pure ->
      let ret = Value.to_syn ret in
      let asrt =
        let opaque id = State.opaque_syn id ret in
        Logic.Asrt.make ~pure
          ~spatial:(match ty with TVar (Free id) -> [ opaque id ] | _ -> [])
      in
      let witness = Witness.Value (ty, ret) in
      { ret; asrt; witness })

(* A client builds a raw pointer without the library as a null pointer, which
   the witness names by a fresh variable *)
let null (ty : Types.ty) : t list =
  let ret = Value.to_syn (Typed.as_any (Typed.Ptr.null_f ())) in
  Rustsymex.run ~stats:Caller ~mode:UX @@ Witness.fresh_name ()
  |> ListLabels.map ~f:(fun (name, pure) ->
      let asrt = Logic.Asrt.make ~pure ~spatial:[] in
      let witness = Witness.Value (ty, Value.to_syn name) in
      { ret; asrt; witness })

(* The summary of [MaybeUninit<T>], the union [adt], that a client builds with
   [uninit()], which leaves its bytes uninitialised. [new(t)] is not built, as a
   value of the type variable [T] needs drop, which the union never runs: the
   client would leak [t]. *)
let maybe_uninit (adt : Types.type_decl_ref) =
  Rustsymex.run ~stats:Caller ~mode:UX @@ Witness.fresh_name ()
  |> List.map (fun (name, pure) ->
      let ret = Value.to_syn Typed.(as_any (Adt.mk_union adt [])) in
      let asrt = Logic.Asrt.make ~pure ~spatial:[] in
      let witness =
        let callee = Witness.Assoc (adt, "uninit") in
        let ret = Value.to_syn name in
        Witness.Call { callee; args = []; ret; stmts = []; result = ret }
      in
      { ret; asrt; witness })

(* The summaries that we trust for the types of the standard library, by lang
   item, as values that a safe client builds by calls that are not analysed.
   They only add values of inputs, each with the witness that builds it, so they
   need no trust in the implementation of the type: a value that the library
   returns is kept as a summary of its own. This replaces analysing the type's
   functions, which would need the summaries of the libraries that a crate
   depends on. *)
let trusted = [ (Types.RustcLangItemMaybeUninit, maybe_uninit) ]

(* What becomes of a path that terminates successfully *)
type outcome =
  | Made of t  (** Its summary: the path leaks nothing *)
  | Leaks of t option * (Types.type_var_id * int) list
      (** The path leaks, which is reported, with the number of values of each
          type variable live at the end of its witness; the summary of the rest,
          if it can be summarised *)
  | Gives_up of string  (** The path cannot be summarised, for this reason *)

let make (ret : Value.t) (witness : Witness.t) (st : State.SM.st)
    (pcs : Typed.Expr.t list) ~(forgotten : Value.t list) ~(ty : Types.ty)
    ~(sized : Types.type_var_id list) : outcome =
  let ret = Value.to_syn ret in
  let spatial = State.to_syn @@ State.of_opt st in
  let forgotten = List.map Value.to_syn forgotten in
  let witness = Witness.to_syn witness in
  let check_leaks = not (Config.get ()).ignore_leaks in
  let spatial, pure, leak =
    Prune.prune ~check_leaks ~ty ~sized ~ret ~forgotten ~witness ~pcs spatial
  in
  (* A static has a single address, but each execution allocates its own copy: a
     summary that holds one would let it differ from the static *)
  let static = List.exists State.is_static spatial in
  let summ = { ret; asrt = Logic.Asrt.make ~spatial ~pure; witness } in
  match leak with
  | Some (Unwitnessable, _) -> Gives_up "Unwitnessable leak"
  | Some (Forgotten, live) -> Leaks ((if static then None else Some summ), live)
  | Some (Held, live) -> Leaks (None, live)
  | None -> if static then Gives_up "Static in a summary" else Made summ

let produce (summ : t) (st : State.SM.st) :
    (Value.t * Witness.t * State.SM.st) Rustsymex.Producer.t =
  let open Rustsymex.Producer.Syntax in
  let* ret = Rustsymex.Producer.apply_subst Value.subst summ.ret in
  let* st = Logic.Asrt.Execute.produce summ.asrt st in
  let* witness = Rustsymex.Producer.apply_subst Witness.subst summ.witness in
  Rustsymex.Producer.return (ret, witness, st)

let consume (summ : t) (ret : Value.t) (st : State.SM.st) :
    (State.SM.st, State.syn list) Rustsymex.Consumer.t =
  let open Rustsymex.Consumer.Syntax in
  (* The sizes in a pointer depend on the layouts of the type variables: the
     atoms that bind them have to be consumed before learning from [ret], which
     [learnable_value] relies on. *)
  let* remaining, st = Logic.Asrt.Execute.consume_partial summ.asrt st in
  let* () = Value.learn_eq summ.ret ret in
  Logic.Asrt.Execute.consume remaining st

(* The value of a summary that [consume] can learn from [v]: its parts that
   [consume] cannot learn are tied to fresh variables, where the heap state [st]
   holds the layouts of the type variables, which [consume] learns before the
   value *)
let learnable_value (st : State.SM.st) (v : Value.t) : Value.t Rustsymex.t =
  Value.make_learnable ~learned:(List.map snd (State.layouts st)) v

(* Whether the values [v1] and [v2] may be equal: they have no different
   variants or constants at the same position, nor unions of different blocks,
   which are not learned from one another *)
let rec may_equal v1 v2 =
  match (Typed.Svalue.kind v1, Typed.Svalue.kind v2) with
  | Extension (Svalue.Ext.Union bs1), Extension (Svalue.Ext.Union bs2) ->
      Svalue.Ext.same_blocks bs1 bs2
  | Extension (Svalue.Ext.Tuple l1), Extension (Svalue.Ext.Tuple l2) ->
      may_equal_list l1 l2
  | ( Extension (Svalue.Ext.Enum (var1, l1)),
      Extension (Svalue.Ext.Enum (var2, l2)) ) ->
      Types.equal_variant_id var1 var2 && may_equal_list l1 l2
  | BitVec z1, BitVec z2 -> Z.equal z1 z2
  | Bool b1, Bool b2 -> Bool.equal b1 b2
  | _ -> true

and may_equal_list l1 l2 =
  List.compare_lengths l1 l2 <> 0 || List.for_all2 may_equal l1 l2

(* The number of heap blocks of [summ] *)
let num_blocks (summ : t) =
  List.filter_map
    (function
      | (Spatial (State.Ser_heap (loc, _)) : State.syn Logic.Asrt.atom) ->
          Some loc
      | Spatial _ | Pure _ -> None)
    summ.asrt
  |> List.sort_uniq Typed.Svalue.compare
  |> List.length

(* Necessary conditions for [s_pre] to imply [s_post], checked syntactically:
   their values may be equal, and the blocks of [s_post] are consumed by
   distinct blocks of [s_pre], which must all be consumed. *)
let may_imply s_pre s_post =
  may_equal s_pre.ret s_post.ret && num_blocks s_pre = num_blocks s_post

(* Whether the state [st] left after consuming a summary is empty, but for
   unexposed decays and layouts of type variables. They only fix the address of
   a block, or the layout of a type variable, which a state without them can
   still give it when it is first needed. *)
let is_empty_but_decays (st : State.SM.st) =
  List.for_all
    (function
      | State.Ser_pointers
          ( Sptr.DecayMap.Ser_decays (_, { exposed = false; _ })
          | Sptr.DecayMap.Ser_layouts _ ) ->
          true
      | _ -> false)
    (State.to_syn (State.of_opt st))

let implication_give_up_reasons = "ruxt.implication-give-up-reasons"

let implies ?names s_pre s_post =
  may_imply s_pre s_post
  &&
  let section_name =
    match names with
    | Some (pre, post) -> Fmt.str "Checking %s implies %s" pre post
    | None -> "Checking summary implication"
  in
  let@ () = L.with_section section_name in
  let process =
    let open Rustsymex.Syntax in
    (* Make sure we run the producer inside the symex *)
    let* () = Rustsymex.return () in
    let subst = Typed.Expr.Subst.empty in
    let* (ret, _, st), _ =
      Rustsymex.Producer.run ~subst @@ produce s_pre State.empty
    in
    Rustsymex.Consumer.run ~subst @@ consume s_post ret st
  in
  (* A give-up only makes the check fail, conservatively keeping both summaries:
     it is recorded apart from those that lose paths *)
  let branches, stats =
    Soteria.Stats.As_ctx.with_ () @@ fun () ->
    try Some (Rustsymex.run ~stats:Caller ~mode:OX process)
    with Soteria.Symex.Gave_up _ -> None
  in
  Soteria.Stats.iter
    (fun key entry ->
      let key =
        if String.equal key Soteria.Symex.StatKeys.give_up_reasons then
          implication_give_up_reasons
        else key
      in
      Soteria.Stats.As_ctx.push_entry key entry)
    stats;
  (* The implication holds if every branch consumes [s_post] entirely *)
  match branches with
  | None | Some [] -> false
  | Some branches ->
      List.for_all
        (function
          | Soteria.Soteria_std.Compo_res.Ok (st, _), _ ->
              is_empty_but_decays st
          | _ -> false)
        branches

(* Renames the type variables of [summ] with [f]. *)
let rename_tvars f (summ : t) : t =
  {
    ret = Value.rename_tvars f summ.ret;
    asrt = Logic.Asrt.rename_tvars State.rename_tvars f summ.asrt;
    witness = Witness.rename_tvars f summ.witness;
  }

module Context = struct
  module M = Stdlib.Map.Make (struct
    type t = Types.ty

    let compare = Types.compare_ty
  end)

  exception TypeNotSupported

  let type_not_supported (_ : Types.ty) = raise TypeNotSupported

  (* Each custom type has separate lists for visited, unvisited and staged
     summaries *)
  type value = Client of t list | Custom of t list * t list * t list
  type nonrec t = (t list * t list * t list) M.t

  (* Client types have values that a client makes without the library or any
     summary: scalars, opaque values of type variables, whose type the client
     chooses, and thin raw pointers *)
  let is_client_ty ty =
    match ty with
    | Types.(TScalar _ | TVar _) -> true
    | TRawPtr (pointee, _) -> not (Layout.is_dst pointee)
    | _ -> false

  (* The values that a client makes of the client type [ty]: any value of a
     scalar or a type variable, but only null for a raw pointer, as a client
     cannot make one with the provenance of an allocation that it does not own;
     addresses without provenance are a possible extension *)
  let client_values ty =
    match ty with Types.TRawPtr _ -> null ty | _ -> nondet ty

  (* A tuple has no summaries of its own: a client can build one from any values
     of its components, and move its components out of it, so it is split into
     its components, whose summaries are kept instead *)
  let ( let@ ) (ty, default) f =
    if Types.is_custom_adt ty then f () else default

  let find ty (ctx : t) : value =
    match ty with
    | Types.TAdt _ ->
        let key = Types.canonical ty in
        let visited, unvisited, staged =
          Option.value ~default:([], [], []) (M.find_opt key ctx)
        in
        let inst = List.map (rename_tvars (Types.of_canonical ty)) in
        Custom (inst visited, inst unvisited, inst staged)
    | ty when is_client_ty ty -> Client (client_values ty)
    | ty -> type_not_supported ty

  let iter_summs tys (ctx : t) f =
    let rec aux ?(visited = false) ?(curr = []) ?(acc = []) = function
      | [] ->
          let acc = if visited then acc else curr :: acc in
          let rec aux' ?(acc = []) = function
            | [] -> f (List.rev acc)
            | summs :: rest ->
                List.iter (fun s -> aux' ~acc:(s :: acc) rest) summs
          in
          List.iter aux' acc
      | Client summs :: values -> aux values ~curr:(summs :: curr) ~acc
      | Custom (visited, unvisited, _) :: values ->
          let summs =
            ListLabels.fold_left values ~init:(unvisited :: curr)
              ~f:(fun acc -> function
              | Client summs -> summs :: acc
              | Custom (visited, unvisited, _) -> (visited @ unvisited) :: acc)
          in
          aux values ~visited:true ~curr:(visited :: curr) ~acc:(summs :: acc)
    in
    try aux (List.rev_map (fun ty -> find ty ctx) tys)
    with TypeNotSupported -> ()

  let stage ty summ (ctx : t) : t =
    let@ () = (ty, ctx) in
    let key = Types.canonical ty in
    let summ = rename_tvars (Types.to_canonical ty) summ in
    let exception SummaryAlreadyExists in
    let[@tail_mod_cons] rec filter i = function
      | [] -> []
      | x :: l ->
          if implies ~names:("this summary", Fmt.str "summary %d" i) summ x then
            raise SummaryAlreadyExists
            (* The new summary implies an existing summary: discard the new
               summary *)
          else if implies ~names:(Fmt.str "summary %d" i, "this summary") x summ
          then filter (i + 1) l
            (* An existing summary implies the new summary: discard the existing
               summary *)
          else x :: filter (i + 1) l
    in
    let opt_cons = function
      | None -> Some ([], [], [ summ ])
      | Some (visited, unvisited, staged) as summs -> (
          try
            Some (filter 0 visited, filter 0 unvisited, summ :: filter 0 staged)
          with SummaryAlreadyExists -> summs)
    in
    M.update key opt_cons ctx

  let commit (ctx : t) : t = M.map (fun (v, u, s) -> (u @ v, s, [])) ctx

  (* The context that holds the summaries of the generic instances of the
     trusted types that the crate declares; their instances at concrete types
     are left to specialisation *)
  let init () : t =
    let instance (id, ({ item_meta; generics; _ } : Types.type_decl)) =
      Option.bind (fun item -> List.assoc_opt item trusted) item_meta.lang_item
      |> Option.map (fun summaries ->
          let generics = TypesUtils.generic_args_of_params () generics in
          let adt : Types.type_decl_ref = { id; generics; builtin = None } in
          (Types.TAdt adt, summaries adt))
    in
    Types.TypeDeclId.Map.bindings (Crate.get_crate ()).type_decls
    |> List.filter_map instance
    |> ListLabels.fold_left ~init:M.empty ~f:(fun ctx (ty, summs) ->
        ListLabels.fold_left summs ~init:ctx ~f:(fun ctx summ ->
            stage ty summ ctx))
    |> commit

  (* The context with every committed summary visited, or every committed
     summary unvisited; staged summaries stay staged *)
  let visit_all (ctx : t) : t = M.map (fun (v, u, s) -> (u @ v, [], s)) ctx
  let unvisit_all (ctx : t) : t = M.map (fun (v, u, s) -> ([], u @ v, s)) ctx

  let pp_summs kind fmt = function
    | [] -> Fmt.pf fmt "%s: none" kind
    | summs ->
        Fmt.pf fmt "@[<v 2>%s:@ %a@]" kind (Fmt.list ~sep:Fmt.cut pp) summs

  let pp fmt (ctx : t) =
    let pp_entry fmt (key, (visited, unvisited, staged)) =
      Fmt.pf fmt "@[<v 2>%a:@ %a@ %a@ %a@]"
        (Crate.mk_pp PrintFmt.pp_ty)
        key (pp_summs "visited") visited (pp_summs "unvisited") unvisited
        (pp_summs "staged") staged
    in
    Fmt.pf fmt "@[<v>%a@]" (Fmt.list ~sep:Fmt.cut pp_entry) (M.bindings ctx)
end
