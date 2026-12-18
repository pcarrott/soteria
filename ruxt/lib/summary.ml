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

  (* Maps the value that the heap of [syn] stores, if any, with [f] *)
  let map_mem_val f : syn -> syn =
    let block : Tree_block.syn -> Tree_block.syn = function
      | MemVal m -> MemVal { m with v = f m.v }
      | Bound _ as b -> b
    in
    function
    | Ser_heap (loc, ({ node = Alive (Ser_block b); _ } as heap)) ->
        Ser_heap (loc, { heap with node = Alive (Ser_block (block b)) })
    | syn -> syn

  let rename_tvars f : syn -> syn = function
    | Ser_opaques (id, (owned, dropped)) ->
        Ser_opaques
          ( f id,
            ( List.map (Typed.rename_tvars f) owned,
              List.map (Typed.rename_tvars f) dropped ) )
    | Ser_pointers (Sptr.DecayMap.Ser_layouts (id, layout)) ->
        Ser_pointers (Sptr.DecayMap.Ser_layouts (f id, layout))
    | syn ->
        map_mem_val
          (function
            | SScalar v -> SScalar (Typed.rename_tvars f v)
            | SAggregate (v, ty) ->
                SAggregate (Typed.rename_tvars f v, Types.map_ty f ty)
            | v -> v)
          syn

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
    Rustsymex.fold_list ~init:[] (layouts st)
      ~f:(fun acc (id, (layout : Layout.Ctx.Var_layout.t)) ->
        Rustsymex.map
          (fun zero -> if zero then acc else id :: acc)
          (Rustsymex.assert_ (layout.size ==@ Typed.Syntax.Usize.(0s))))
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

(* Whether [summ] mentions a value of the type variable [id] that lost its
   identity, as it is zero-sized *)
let mentions_wildcard id (summ : t) =
  Value.mentions_wildcard id summ.ret
  || Logic.Asrt.exists_value (Value.mentions_wildcard id) summ.asrt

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
  let learned =
    ListLabels.map (State.layouts st)
      ~f:(fun (_, (layout : Layout.Ctx.Var_layout.t)) -> layout.size)
  in
  Value.make_learnable ~learned v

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
