open Charon
open Soteria_rust_lib
module Typed = Witness.Typed
module Value = Witness.Value
module State = Summary.State
module Logic = Summary.Logic

(* The opaque values of the type variable [id] in the atoms [asrt], owned and
   dropped, and the other atoms *)
let take_opaques id (asrt : State.syn Logic.Asrt.t) =
  ListLabels.fold_right asrt
    ~init:(([], []), [])
    ~f:(fun atom (opaques, asrt) ->
      match (atom : State.syn Logic.Asrt.atom) with
      | Spatial (Ser_opaques (id', opaques))
        when Types.TypeVarId.equal_id id id' ->
          (opaques, asrt)
      | atom -> (opaques, atom :: asrt))

(* The opaque values of the type variable [id] that the witness [w] takes *)
let opaque_inputs id (w : Witness.syn) =
  let keep vs ty v =
    ((if Types.equal_tvar id ty then v :: vs else vs), Witness.Value (ty, v))
  in
  Witness.fold_map_inputs keep [] w |> fst |> List.rev

(* Produces the summaries that [supplied] pairs with opaque values, binding each
   value to that of its summary, with the substitution and the witnesses of the
   summaries. Dropping a value consumes its resources: one that is not [owned]
   any more only keeps the facts of its summary that its witness relies on, the
   path condition and the layouts of the type variables that it constrains. *)
let supply ~owned supplied =
  let open Rustsymex.Syntax in
  let+ st, subst, witnesses =
    Rustsymex.fold_list supplied ~init:(None, Typed.Expr.Subst.empty, [])
      ~f:(fun (st, subst, witnesses) (v, (s : Summary.t)) ->
        let s =
          if List.exists (Typed.Svalue.equal v) owned then s
          else
            let is_fact : State.syn Logic.Asrt.atom -> bool = function
              | Pure _ | Spatial (Ser_pointers (Ser_layouts _)) -> true
              | Spatial _ -> false
            in
            { s with asrt = List.filter is_fact s.asrt }
        in
        let* (ret, witness, st), _ =
          Rustsymex.Producer.run ~subst:Typed.Expr.Subst.empty
          @@ Summary.produce s st
        in
        match Typed.Expr.Subst.learn subst v ret with
        | Some subst -> Rustsymex.return (st, subst, witness :: witnesses)
        | None -> Rustsymex.vanish ())
  in
  (st, subst, List.rev witnesses)

(* The layout of [ty] in the heap state [st] *)
let layout_of ty st =
  let open Rustsymex.Syntax in
  let* res, st =
    State.SM.run_with_state ~state:st (State.lift_layout (Layout.layout_of ty))
  in
  match res with
  | Compo_res.Ok layout -> Rustsymex.return (layout, st)
  | _ -> Rustsymex.vanish ()

(* Assumes that the layout of the type variable [id] in the heap state [st] is
   [ty_layout], which constrains the sizes and offsets that depend on it. The
   entry of [id] in [st] is then removed, as no type mentions [id] any more. *)
let equate_layout id (ty_layout : Layout.t) st =
  let open Rustsymex.Syntax in
  let open Typed.Infix in
  let* id_layout, st = layout_of (TVar (Free id)) st in
  let* () =
    Rustsymex.assume
      [ id_layout.size ==@ ty_layout.size; id_layout.align ==@ ty_layout.align ]
  in
  let+ (), st =
    State.SM.run_with_state ~state:st (State.lift_layout (Layout.Ctx.forget id))
  in
  st

(* Pins the type variable [id] of the atoms [asrt], whose values are the
   variables that satisfy [is_opaque], to the type [ty] of layout [ty_layout].
   Stores keep a value with its type only when its layout is an aggregate, which
   that of [id] is not. Opaque values are distinct resources, which values of
   [ty] need not be. *)
let pin_asrt id ty ty_layout ~is_opaque (asrt : State.syn Logic.Asrt.t) =
  let aggregate = Layout.is_aggregate ty_layout in
  let pin_mem_val : State.Tree_block.MemVal.syn -> State.Tree_block.MemVal.syn =
    function
    | SScalar v when aggregate && is_opaque v -> SAggregate (v, ty)
    | SAggregate (v, ty') -> SAggregate (v, Types.subst_ty id ty ty')
    | v -> v
  in
  ListLabels.filter_map asrt ~f:(function
    | Logic.Asrt.Spatial syn ->
        Some (Logic.Asrt.Spatial (State.map_mem_val pin_mem_val syn))
    | Pure v ->
        Summary.Prune.without_distinct is_opaque v
        |> Option.map (fun v -> Logic.Asrt.Pure v))

(* Pins the type variable [id] of the witness [w] to the type [ty]: its opaque
   values, in the order of [opaque_inputs], are replaced by the witnesses [ws],
   which do not mention [id], and then [id] by [ty] in the other types, like the
   type arguments of calls *)
let pin_witness id ty ws (w : Witness.t) : Witness.t =
  let fill ws ty v =
    match ws with
    | w :: ws when Types.equal_tvar id ty -> (ws, w)
    | ws -> (ws, Witness.Value (ty, v))
  in
  snd (Witness.fold_map_inputs fill ws w)
  |> Witness.map_values ~tys:(Types.substitution id ty) Fun.id

(* Whether the type variable [id] of [summ] cannot be pinned to the type [ty],
   given its [inputs], the [opaque_inputs] of its witness, and its opaque values
   [owned] and [dropped] *)
let refused (summ : Summary.t) id ty ~inputs (owned, dropped) =
  let mem l v = List.exists (Typed.Svalue.equal v) l in
  (* No value of [ty] stands for one of [id] that lost its identity *)
  Summary.mentions_wildcard id summ
  (* A type that holds a value of [id] never uses its niche, unlike one that
     holds a value of [ty] when [ty] has one: their layouts would differ *)
  || Option.is_some (Layout.npo_tag ty)
  (* The drop of a value that is still reachable may have changed it *)
  || (not (List.is_empty dropped))
  || (not (List.for_all (mem inputs) owned))
  (* The drop of a value of [ty] may panic if it runs a [Drop] impl *)
  || ((not (List.for_all (mem owned) inputs)) && Drop.may_run_impl ty)

(* Pins the type variable [id] of [summ] to the type [ty], where [supplied]
   pairs its [opaque_inputs] with the summaries of [ty] that give their values.
   The opaque values of [id] that [summ] owns are [owned], rather than in its
   assertion. The result, of type [specialised], holds a summary per satisfiable
   branch. *)
let pin_summary ~specialised ~owned (summ : Summary.t) id (ty : Types.ty)
    (supplied : (Value.syn * Summary.t) list) : Summary.t list =
  let is_opaque v =
    List.exists (fun (v', _) -> Typed.Svalue.equal v v') supplied
  in
  let process =
    let open Rustsymex.Syntax in
    let* () = Rustsymex.return () in
    let* st, subst, witnesses = supply ~owned supplied in
    let* ty_layout, st = layout_of ty st in
    let asrt = pin_asrt id ty ty_layout ~is_opaque summ.asrt in
    let* (ret, witness, st), _ =
      Rustsymex.Producer.run ~subst @@ Summary.produce { summ with asrt } st
    in
    let+ st = equate_layout id ty_layout st in
    (ret, pin_witness id ty witnesses witness, st)
  in
  Rustsymex.run ~stats:Caller ~mode:UX process
  |> List.filter_map (fun ((ret, witness, st), pcs) ->
      (* Unlike after a call, no owned value should be unreachable, so whether
         type variables are zero-sized need not be asked: a value that was would
         count as leaked, and the summary would be dropped *)
      let sized = List.map fst (State.layouts st) in
      let forgotten = [] and ty = specialised in
      match Summary.make ret witness st pcs ~forgotten ~ty ~sized with
      | Made summ -> Some summ
      | Leaks _ | Gives_up _ -> None)

(** How the summaries of a type [general] specialise to a more specific type:
    its type variable [id] is pinned to the type [ty], and [rename] renames its
    other type variables to those of the more specific type, or else out of
    their way. [specialised] is the type of the specialised summaries, and
    [remaining] the number of type variables of [general] that are left to pin
    to reach the more specific type, [id] included. *)
type pin = {
  id : Types.type_var_id;
  ty : Types.ty;
  rename : Types.type_var_id -> Types.type_var_id;
  specialised : Types.ty;
  remaining : int;
}

(** How the summaries of [general] specialise to [target], if [target] is an
    instance of [general] that pins at least one of its type variables *)
let pin ~general target : pin option =
  let open Option.Syntax in
  let* bindings = Types.match_ty general target in
  (* The type variables of [general] that stand for type variables of [target],
     and those that [target] pins *)
  let renamed, pinned =
    ListLabels.partition_map bindings ~f:(function
      | Types.Free id, Types.TVar (Free id') -> Left (id, id')
      | Free id, ty -> Right (id, ty)
      | Bound _, _ -> failwith "Specialise.pin: bound type variable in summary")
  in
  match pinned with
  | [] -> None
  | (id, ty) :: _ ->
      (* The type variables of [general] that stand for type variables of
         [target] are renamed to those; the others, including the pinned one,
         are moved out of their way *)
      let rename id =
        Option.value ~default:(Types.moved_out id) (List.assoc_opt id renamed)
      in
      let id = rename id in
      let specialised = Types.subst_ty id ty (Types.map_ty rename general) in
      Some { id; ty; rename; specialised; remaining = List.length pinned }

(** The specialisations of the summaries [summs] of a type with [pin], given the
    summaries [supplied] of the pinned type, in every combination *)
let summaries { id; ty; rename; specialised; remaining = _ }
    (summs : Summary.t list) (supplied : Summary.t list) =
  ListLabels.concat_map summs ~f:(fun summ ->
      let summ = Summary.rename_tvars rename summ in
      let inputs = opaque_inputs id summ.witness in
      let ((owned, _) as opaques), asrt = take_opaques id summ.asrt in
      if refused summ id ty ~inputs opaques then []
      else
        let summ = { summ with asrt } in
        let specialise = pin_summary ~specialised ~owned summ id ty in
        let pair input = List.map (fun summ -> (input, summ)) supplied in
        let choices = List.map pair inputs in
        Iter.(of_list_product choices |> flat_map_l specialise |> to_list))
