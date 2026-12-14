open Charon
open Soteria_rust_lib
module State = Summary.State
module Typed = Summary.Typed
module Rust_interp = Interp.Make (State)

(* [State.SM] over the witness monad: the heap state is run before the witness
   is, and the [^] operators of its syntax lift computations of [State.SM]. The
   heap state is paired with the values that were forgotten rather than dropped,
   as their drop could not be run. *)
module StateM = struct
  module Base =
    Soteria.Sym_states.State_monad.Make
      (Witness.WM)
      (struct
        type t = State.SM.st * Summary.Value.t list
      end)

  include Base

  let with_call fun_decl = lift (Witness.WM.with_call fun_decl)
  let ret_var = lift Witness.WM.ret_var
  let add_arg arg = lift (Witness.WM.add_arg arg)
  let add_stmt stmt = lift (Witness.WM.add_stmt stmt)
  let set_result var = lift (Witness.WM.set_result var)
  let add_scoped var how = lift (Witness.WM.add_scoped var how)
  let get_heap () = map (fun (st, _) -> st) (get_state ())
  let set_heap st = map_state (fun (_, forgotten) -> (st, forgotten))
  let forget v = map_state (fun (st, forgotten) -> (st, v :: forgotten))

  let lift_state (x : 'a State.SM.t) : 'a t =
   fun (st, forgotten) ->
    Witness.WM.lift
    @@ Rustsymex.map (fun (v, st) -> (v, (st, forgotten)))
    @@ x st

  let lift x = lift (Witness.WM.lift x)

  module Result = struct
    include Result

    (* Runs [x] from an empty heap and witness *)
    let run x =
      Base.run_with_state ~state:(State.empty, []) x
      |> Witness.WM.run_with_witness ~witness:Witness.empty
  end

  module Syntax = struct
    include Syntax

    let ( let**^ ) x f = Result.bind f (lift_state x)
    let ( let++^ ) x f = Result.map f (lift_state x)
  end

  open Syntax

  (* Zero-sized values are not allocated: their pointers are dangling *)
  let free ?heap ptr =
    let ptr = Summary.Value.as_ptr ptr in
    match
      Typed.Svalue.Bool.to_bool
        (Typed.Expr.of_value (Typed.Ptr.has_provenance (Typed.Ptr.ptr_of ptr)))
    with
    | Some false -> Result.ok ()
    | _ -> lift_state @@ State.free ?heap ptr

  (* Allocates a pointer and stores [v] inside *)
  let box ty v =
    let**^ ptr = State.alloc_ty ty in
    let++^ () = State.store (Summary.Value.as_ptr ptr) ty v in
    ptr

  (* Allocates a place on the stack and stores [v] inside, for a value that the
     witness keeps in a local variable *)
  let place ty v =
    let**^ ptr =
      State.with_alloc_kind Common.Alloc_kind.Stack (fun () ->
          State.alloc_ty ty)
    in
    let++^ () = State.store (Summary.Value.as_ptr ptr) ty v in
    ptr

  (* Reads the value behind [ptr] and frees it *)
  let unbox ty ptr =
    let**^ v = State.load (Summary.Value.as_ptr ptr) ty in
    let++ () = free ptr in
    v

  (* Runs an interpreter computation from the current state. The state of an
     error or a missing resource holds the layouts of the type variables that
     its witness needs. *)
  let lift_interp f =
    let* state = get_heap () in
    let* res, state = lift (f ~state) in
    let+ () = set_heap state in
    res
end

open StateM.Syntax

let exec_fun ~args fun_decl =
  StateM.lift_interp (Rust_interp.exec_fun_compo ~args fun_decl)

(* Produces the summary [summ], returning its value along with its witness *)
let run_producer (summ : Summary.t) : (Summary.Value.t * Witness.t) StateM.t =
  let* state = StateM.get_heap () in
  let* (ret, witness, state), _ =
    let subst = Summary.Typed.Expr.Subst.empty in
    StateM.lift
      (let open Rustsymex.Syntax in
       let* res = Rustsymex.Producer.run ~subst @@ Summary.produce summ state in
       (* Production does not check that the summary agrees with the state, e.g.
          on the layouts of the type variables, which execution relies on *)
       let+ () = Rustsymex.check_feasible () in
       res)
  in
  let+ () = StateM.set_heap state in
  (ret, witness)

(* The value that a summary keeps for the inferred value [v] of type [ty]: the
   validity invariants of [ty] are assumed for [v], and the parts of [v] that
   implications between summaries cannot learn are tied to fresh variables *)
let summary_value ty v =
  let* () = StateM.lift @@ Summary.Value.assume_valid ty v in
  let* st = StateM.get_heap () in
  StateM.lift @@ Summary.learnable_value st v

module Drops = Drop.Make (struct
  include StateM.Base

  let lift = StateM.lift
  let lift_state = StateM.lift_state
  let forget = StateM.forget
  let box = StateM.box
  let free = StateM.free

  let exec_fn_ptr fn_ptr args =
    StateM.lift_interp (Rust_interp.exec_fn_ptr_compo ~args fn_ptr)
end)

(* [exec_read copy ty ptr] reads through the shared reference output by the call
   with safe code: by copying the value when it is [Copy], and otherwise by
   passing the reference to [std::hint::black_box], which validates and retags
   it on entry, like any reference argument, but does not read the value
   itself *)
let exec_read copy ty ptr =
  let* var = StateM.ret_var in
  let ptr = Summary.Value.as_ptr ptr in
  if Copy.mem copy ty then
    let* copy = StateM.lift (Witness.fresh_name ()) in
    let* () = StateM.add_stmt (Witness.Read (var, Some copy)) in
    let++^ _ = State.load ptr ty in
    ()
  else
    let* () = StateM.add_stmt (Witness.Read (var, None)) in
    let**^ () = State.Sptr.check_aligned ptr ty in
    let**^ () = State.Sptr.check_non_dangling ptr ty in
    let**^ ptr = State.borrow ~protect:true ptr (TRef (RErased, ty, RShared)) in
    StateM.lift_state @@ State.unprotect ptr ty

(* [exec_drop drops copy ty ?var value] drops the value named [var] in the
   witness, or the output of the call by default, which is either a [`Value], or
   in a [`Place] that it is moved out of. A value whose drop cannot be run is
   forgotten, with [std::mem::forget] in the witness. *)
let exec_drop drops copy ty ?var value =
  let* var =
    match var with Some var -> StateM.return var | None -> StateM.ret_var
  in
  let needs = Drop.needs_drop drops ty in
  let* () =
    match (needs, value) with
    | Drop.Unknown, _ -> StateM.add_stmt (Witness.Forget var)
    (* Dropping a [Copy] value or a reference does nothing: it is only moved *)
    | Drop.No, `Place _ when Copy.mem copy ty || [%matches? Types.TRef _] ty ->
        let* keep = StateM.lift (Witness.fresh_name ()) in
        StateM.add_stmt (Witness.Keep (keep, var))
    | Drop.Yes, _ | Drop.No, `Place _ -> StateM.add_stmt (Witness.Drop var)
    | Drop.No, `Value _ -> StateM.return ()
  in
  let** v =
    match value with
    | `Value v -> StateM.Result.ok v
    | `Place ptr -> StateM.unbox ty ptr
  in
  match needs with
  | Drop.Unknown ->
      let* () = StateM.forget v in
      StateM.Result.ok ()
  | Drop.Yes | Drop.No -> Drops.drop_value drops ty v

(* [exec_write drops copy ty ptr v src] writes [v], witnessed by [src], behind
   the mutable reference output by the call with [std::mem::replace], and drops
   the old value *)
let exec_write drops copy ty ptr v src =
  let* var = StateM.ret_var in
  let* old_var = StateM.lift (Witness.fresh_name ()) in
  let* () = StateM.add_stmt (Witness.Write (var, src, old_var)) in
  let**^ old = State.load (Summary.Value.as_ptr ptr) ty in
  let**^ () = State.store (Summary.Value.as_ptr ptr) ty v in
  exec_drop drops copy ty ~var:old_var (`Value old)

(* [exec_drop_in_place drops ty ~var ptr] drops the value named [var] in the
   witness in the place [ptr], without moving it, as it may point to itself, and
   frees the place, like a variable at the end of its scope. The witness cannot
   move it either: when it needs drop, the witness moves it into a block around
   the call, at the end of which it is dropped. *)
let exec_drop_in_place drops ty ~var ptr =
  let* () =
    match Drop.needs_drop drops ty with
    | Drop.No -> StateM.return ()
    | Drop.Yes -> StateM.add_scoped var `Drop
    | Drop.Unknown ->
        failwith "Expected the drop of a value dropped in place to be known"
  in
  let** () = Drops.drop_place drops ty ptr in
  StateM.free ptr

(* [exec_forget_in_place ~var ty ptr] forgets the value named [var] in the
   witness in the place [ptr], and frees the place, like a variable that holds a
   [ManuallyDrop] at the end of its scope: the witness wraps the value in
   [ManuallyDrop] in a block around the call, as it cannot move it either. *)
let exec_forget_in_place ~var ty ptr =
  let* () = StateM.add_scoped var `Forget in
  let**^ v = State.load (Summary.Value.as_ptr ptr) ty in
  let* () = StateM.forget v in
  StateM.free ptr
