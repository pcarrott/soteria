open Charon
open Soteria.Soteria_std
module Interp_ = Interp
module Config_ = Config
open Soteria_rust_lib
module Interp = Interp_
module Config = Config_
module Typed = Summary.Typed
module State = Summary.State
module SM = Interp.StateM
open SM.Syntax

(* A computation that goes wrong with an error, or with the resources that it
   misses *)
type 'a res = ('a, Error.with_trace, State.syn list) SM.Result.t

(* A run on summaries of the leaves of the argument types, which outputs a value
   with its type *)
type fn = Summary.t list -> (Types.ty * Summary.Value.t) res
type t = { callee : Witness.callee; fn : fn }

let pp_name ft { callee; _ } = Witness.pp_callee_name ft callee

(* The kind and the components of a value of type [ty] that is built from its
   components *)
let composite (ty : Types.ty) =
  Types.components ty
  |> Option.map @@ fun tys ->
     match ty with
     | TAdt { builtin = Some TBox; _ } -> (`Box, tys)
     | _ -> (`Tuple, tys)

(* The place of a reference argument: the lifetime and the pointee type of the
   reference, its pointer, and the variable of its value in the witness *)
type arg_place = Types.region * Types.ty * (Summary.Value.t * Summary.Value.t)

(* What is produced from summaries, with the places of its references and the
   remaining summaries *)
type 'a produced = 'a * arg_place list * Summary.t list

(* Produces a value of type [ty], along with its witness as an argument, from
   the summaries [summs] of types [Types.leaves ty]. A reference points to a
   fresh place on the stack holding its pointee: these places are returned with
   the lifetimes of their references, along with the remaining summaries. *)
let rec produce (ty : Types.ty) summs :
    (Summary.Value.t * Summary.Value.t Witness.arg) produced res =
  match (composite ty, ty, summs) with
  | Some (kind, tys), _, _ ->
      let** values, places, summs = produce_list tys summs in
      let vs, wargs = List.split values in
      let** v =
        match (kind, tys, vs) with
        | `Tuple, _, _ -> SM.Result.ok Typed.(as_any (Adt.mk_tuple vs))
        | `Box, [ pointee ], [ v ] ->
            let++ ptr = SM.box pointee v in
            let ptr = Summary.Value.as_ptr ptr in
            Typed.(as_any (Value_codec.mk_box ptr Adt.unit Adt.unit))
        | `Box, _, _ -> failwith "Expected a single component in a box"
      in
      let* var = SM.lift @@ Witness.fresh_name () in
      let warg =
        Witness.{ ref_kind = None; value = Build (kind, var, wargs) }
      in
      SM.Result.ok ((v, warg), places, summs)
  | None, TRef (r, pointee, ref_kind), _ ->
      let** (v, warg), places, summs = produce pointee summs in
      let* src = SM.lift @@ Witness.of_arg warg in
      let** ptr = SM.place pointee v in
      let var = Witness.result src in
      let warg = Witness.{ ref_kind = Some ref_kind; value = src } in
      SM.Result.ok ((ptr, warg), places @ [ (r, pointee, (ptr, var)) ], summs)
  | None, _, summ :: summs ->
      let* v, src = Interp.run_producer summ in
      let warg = Witness.{ ref_kind = None; value = src } in
      SM.Result.ok ((v, warg), [], summs)
  | None, _, [] -> failwith "Expected a summary for each leaf"

and produce_list tys summs :
    (Summary.Value.t * Summary.Value.t Witness.arg) list produced res =
  match tys with
  | [] -> SM.Result.ok ([], [], summs)
  | ty :: tys ->
      let** value, places, summs = produce ty summs in
      let++ values, places', summs = produce_list tys summs in
      (value :: values, places @ places', summs)

(* The output of a call, with the places of its reference arguments *)
type called = Summary.Value.t * arg_place list

(* Calls [callee], which [exec] runs, with arguments of the types [inputs] *)
let call callee (exec : Summary.Value.t list -> Summary.Value.t res) inputs
    summs : called res =
  let* () = SM.with_call callee in
  (* Check reference arguments and allocate values on heap *)
  let** args, arg_ptrs, _ =
    ListLabels.fold_left inputs
      ~init:(SM.Result.ok ([], [], summs))
      ~f:(fun acc ty ->
        let** args, arg_ptrs, summs = acc in
        let** (arg, warg), places, summs = produce ty summs in
        let* () = SM.add_arg warg in
        SM.Result.ok (arg :: args, arg_ptrs @ places, summs))
  in
  let args = List.rev args in
  (* Symbolically execute the function call *)
  let++ ret = exec args in
  (ret, arg_ptrs)

let return drops copy ty summs (wrapper : called res) : called res =
  let** ret, arg_ptrs = wrapper in
  (* The return value must be valid. It is checked before the arguments are
     dropped, as its references may borrow from them; the values behind
     reference arguments are checked when they are read. *)
  let**^ () =
    State.with_loc_err ~trace:"Return value validity" () (fun () ->
        State.check_validity ~check_refs:false ty ret)
  in
  let++ places =
    match ty with
    | Types.TRef (_, ty, RShared) ->
        (* For shared references, we read from the pointer *)
        let++ () = Interp.exec_read copy ty ret in
        []
    | TRef (_, ty, RMut) ->
        (* For mutable references, we write safe values to the pointer. The
           places that their references point to are bound after the call, and
           are dropped like those of the reference arguments. *)
        let** (rv, src), places, _ = produce ty summs in
        let* src = SM.lift @@ Witness.of_arg src in
        let++ () = Interp.exec_write drops ty ret rv src in
        places
    | _ -> SM.Result.ok []
  in
  (ret, arg_ptrs @ places)

let branch drops lifetimes ty (wrapper : called res) :
    (Types.ty * Summary.Value.t) res =
  (* Obtain the result from the executing the function call *)
  let** ret, arg_ptrs = wrapper in
  (* The places of the reference arguments, in the order in which they are
     dropped, each with whether its value may borrow from itself *)
  let arg_ptrs =
    Lifetimes.drop_order lifetimes arg_ptrs
    |> List.map (fun (r, ty, (ptr, var)) ->
        (Lifetimes.self_borrows lifetimes r ty, (ty, ptr, var)))
  in
  (* Drop the return value *)
  let drop_ret () = Interp.exec_drop drops ty ret in
  (* Drop the reference arguments in place, like variables at the end of their
     scope, or forget them in place when their drop cannot be run *)
  let drop_ptrs ptrs =
    SM.Result.fold_list ptrs ~init:()
      ~f:(fun () (self_borrowed, (ty, ptr, var)) ->
        if
          (self_borrowed && Lifetimes.undroppable drops lifetimes ty)
          || [%matches? Drop.Unknown] (Drop.needs_drop drops ty)
        then Interp.exec_forget_in_place ~var ty ptr
        else Interp.exec_drop_in_place drops ty ~var ptr)
  in
  (* The parts of a value of type [ty] that we can learn from: the value itself,
     or, for a tuple or a box, the learnable parts of its components. Each part
     is given as a function [move_out ~var v], which moves the part out of the
     value [v], named [var] in the witness, drops the rest of [v], and returns
     the part with its type. *)
  let rec learnable_parts ty =
    match composite ty with
    (* An unsized value cannot be moved out of its box, and a value that may
       borrow from the arguments is not learned, as they are dropped *)
    | None when Drop.is_unsized ty || Lifetimes.borrows lifetimes ty -> []
    | None -> [ (fun ~var:_ v -> SM.Result.ok (ty, v)) ]
    | Some (kind, tys) ->
        (* Moves the component [i] out of [v], then the part [move_out] out of
           that component *)
        let move_out_of i move_out ~var v =
          let* vars =
            SM.map_list tys ~f:(fun _ -> SM.lift (Witness.fresh_name ()))
          in
          let* () = SM.add_stmt (Witness.Split (kind, var, vars)) in
          (* The contents of a box are moved out of it, which frees it *)
          let** vs =
            match (kind, tys) with
            | `Tuple, _ -> SM.Result.ok Typed.(Adt.as_tuple (cast v))
            | `Box, [ pointee ] ->
                let ptr, _, _ = Value_codec.unwrap_box (Typed.cast v) in
                let++ v = SM.unbox pointee (Summary.Value.of_ptr ptr) in
                [ v ]
            | `Box, _ -> failwith "Expected a single component in a box"
          in
          let (_, v, var), components =
            List.(take_nth_exn i (combine3 tys vs vars))
          in
          let* () = SM.set_result var in
          let** () =
            SM.Result.fold_list components ~init:() ~f:(fun () (ty, v, var) ->
                Interp.exec_drop drops ty ~var v)
          in
          move_out ~var v
        in
        List.concat
        @@ ListLabels.mapi tys ~f:(fun i ty ->
            List.map (move_out_of i) (learnable_parts ty))
  in
  (* Ends a branch by learning the part [move_out] of the value [v], named
     [var]: the places [ptrs] are dropped after the parts of [v] that are not
     learned, as these may borrow from them *)
  let learn_part ~var move_out v ptrs =
    let** ty, v = move_out ~var v in
    let** () = drop_ptrs ptrs in
    let* v = Interp.summary_value ty v in
    SM.Result.ok (ty, v)
  in
  (* Case 0: we learn from a part of the return value, and drop the rest *)
  let from_ret =
    learnable_parts ty
    |> List.map (fun move_out () ->
        let* var = SM.ret_var in
        learn_part ~var move_out ret arg_ptrs)
  in
  (* Case 0': we drop everything and learn the unit value, which checks that the
     return value can be dropped without leaking *)
  let drop_all () =
    let** () = drop_ret () in
    let** () = drop_ptrs arg_ptrs in
    SM.Result.ok (TypesUtils.mk_unit_ty, Typed.(as_any Adt.unit))
  in
  (* Case 1: for each reference argument, we learn from a part of the value
     behind it, and drop the rest *)
  let from_ptrs =
    List.concat
    @@ ListLabels.mapi arg_ptrs ~f:(fun i (self_borrowed, (ty, ptr, var)) ->
        (* If the value borrows from itself, no part of it can be moved out *)
        if self_borrowed then []
        else
          learnable_parts ty
          |> List.map (fun move_out () ->
              (* The return value and the places dropped before this one may
                 borrow from it, so they are dropped first *)
              let** () =
                let** () = drop_ret () in
                drop_ptrs (List.take i arg_ptrs)
              in
              let* () = SM.set_result var in
              let* () = SM.add_stmt (Witness.Drop (var, `Place `Moved)) in
              let** v = SM.unbox ty ptr in
              learn_part ~var move_out v (List.drop (i + 1) arg_ptrs)))
  in
  SM.branches ((drop_all :: from_ret) @ from_ptrs)

(* An operation that a client runs: a function of the library, or one of the
   language, such as a struct literal. It takes arguments of the types [inputs]
   to an output of type [output], with the outlives relations [declared] between
   their lifetimes, and [exec] runs it, given the drops of the library. *)
type op = {
  callee : Witness.callee;
  inputs : Types.ty list;
  output : Types.ty;
  declared : (Types.region * Types.region) list;
  exec : Drop.t -> Summary.Value.t list -> Summary.Value.t res;
}

let signature { inputs; output; _ } = (inputs, output)

let of_fun (fun_ref : Types.fun_decl_ref) =
  let fun_decl = Crate.get_fun fun_ref.id in
  let callee = Witness.Fun fun_ref in
  let Types.{ inputs; output; _ } = Bounds.signature fun_ref in
  let exec _ args = Interp.exec_fun ~generics:fun_ref.generics fun_decl ~args in
  { callee; inputs; output; declared = Lifetimes.declared fun_decl; exec }

(* The literal of the struct [adt] builds it from values of its fields *)
let literal (adt : Types.type_decl_ref) =
  let callee = Witness.Literal adt in
  let inputs = Crate.as_struct_tys adt and output = Types.TAdt adt in
  let exec _ args = SM.Result.ok Typed.(as_any (Adt.mk_tuple args)) in
  { callee; inputs; output; declared = []; exec }

(* A reference to the struct [adt], for an operation on one of its fields: its
   lifetime is mentioned nowhere else in the signature, as the struct takes no
   lifetimes and the field holds no references *)
let ref_to adt kind =
  TypesUtils.mk_ref_ty (RVar (Free (Types.RegionId.of_int 0))) (TAdt adt) kind

(* The read of the field [field] of the struct [adt], of a [Copy] type, through
   a shared reference: its value is copied out of the struct *)
let getter (adt : Types.type_decl_ref) field =
  let ty = List.nth (Crate.as_struct_tys adt) (Types.FieldId.to_int field) in
  let callee = Witness.Field (adt, field) in
  let inputs = [ ref_to adt RShared ] and output = ty in
  let exec _ args =
    match args with
    | [ r ] ->
        let** ptr = SM.project_field adt field ty r in
        let++^ v = State.load (Summary.Value.as_ptr ptr) ty in
        v
    | _ -> failwith "Expected a single argument to a field read"
  in
  { callee; inputs; output; declared = []; exec }

(* The assignment of a value to the field [field] of the struct [adt] through a
   mutable reference: the old value of the field is dropped in place, then the
   new one is written *)
let setter (adt : Types.type_decl_ref) field =
  let ty = List.nth (Crate.as_struct_tys adt) (Types.FieldId.to_int field) in
  let callee = Witness.Assign (adt, field) in
  let inputs = [ ref_to adt RMut; ty ] and output = TypesUtils.mk_unit_ty in
  let exec drops args =
    match args with
    | [ r; v ] ->
        let** ptr = SM.project_field adt field ty r in
        let** () = Interp.Drops.drop_place drops ty ptr in
        let++^ () = State.store (Summary.Value.as_ptr ptr) ty v in
        Typed.(as_any Adt.unit)
    | _ -> failwith "Expected two arguments to a field assignment"
  in
  { callee; inputs; output; declared = []; exec }

(* Wraps the operation [op] *)
let make drops copy ({ callee; inputs; output = ty; declared; exec } : op) :
    t * Types.ty list =
  let lifetimes = Lifetimes.make declared ~inputs ~output:ty in
  (* The summaries are given for the leaves of the types *)
  let written_tys =
    match ty with TRef (_, ty, RMut) -> Types.leaves ty | _ -> []
  in
  let tys = written_tys @ List.concat_map Types.leaves inputs in
  let fn summs =
    let n = List.length written_tys in
    call callee (exec drops) inputs (List.drop n summs)
    |> return drops copy ty (List.take n summs)
    |> branch drops lifetimes ty
  in
  ({ callee; fn }, tys)

type place = At of Meta.span_data | In of Witness.callee

type bug = {
  leak : bool;
  what : string;
  where : place;
  program : Witness.program;
}

let same_place p p' =
  match (p, p') with
  | At loc, At loc' -> loc = loc'
  | In callee, In callee' -> Witness.same_callee callee callee'
  | (At _ | In _), _ -> false

let same_bug b b' = b.leak = b'.leak && same_place b.where b'.where

let pp_place ft = function
  | At loc ->
      (* A place is in the crate, so its range is stable *)
      Fmt.pf ft "at %a" Common.Charon_util.pp_span_data_with_range loc
  | In callee -> Fmt.pf ft "in %a" Witness.pp_callee_name callee

let pp_bug ft { leak; what; where; program } =
  Fmt.pf ft "%s %a, witnessed by:\n%a\n" what pp_place where
    (Witness.pp_program ~leak) program

(* A bug ends its path *)
let report ?live callee (((res, (state, _)), witness), pcs) =
  let leak, what, where, sized =
    match res with
    (* A call that terminates successfully is a bug only when it leaks *)
    | Compo_res.Ok (_, _, sized) -> (true, "Memory leak", In callee, sized)
    | Missing _ -> (false, "Missing resource", In callee, [])
    | Error (e, trace) ->
        (* An error is located by the innermost element of its trace in a file
           of the crate, or else in the operation run *)
        let crate_name = (Crate.get_crate ()).name in
        let in_crate Soteria.Terminal.Call_trace.{ loc = Meta.{ file; _ }; _ } =
          file.crate_name = crate_name
        in
        let where =
          match List.last_opt (List.filter in_crate trace) with
          | Some { loc; _ } -> At loc
          | None -> In callee
        in
        (false, Fmt.str "%a" Error.pp e, where, [])
  in
  (* A leak is reported at the end of a path that may have learned a value *)
  let witness =
    match res with
    | Ok (ty, _, _) when not (Types.equal_ty ty TypesUtils.mk_unit_ty) ->
        Witness.keep_result witness
    | _ -> witness
  in
  let layouts = State.layouts state in
  let program = Witness.program ~sized ?live ~pcs ~layouts witness in
  { leak; what; where; program }

let exec ~fuel ({ fn; callee } : t) summs =
  (* Symbolically execute the wrapped function call *)
  SM.Result.run
    (let** ty, ret = fn summs in
     (* Only the leak check needs the sized type variables *)
     let* sized =
       if (Config.get ()).ignore_leaks then SM.return []
       else
         let* st = SM.get_heap () in
         SM.lift @@ State.sized_ty_vars st
     in
     SM.Result.ok (ty, ret, sized))
  |> Rustsymex.run ~stats:Caller ~mode:UX ~fuel
  |> ListLabels.fold_left ~init:([], [])
       ~f:(fun ((summs, bugs) as acc) -> function
       (* Panics are safe, but they do not produce a summary either *)
       | ((Compo_res.Error (e, _), _), _), _
         when [%matches?
                `Panic _ | `PanicCheck _ | `FailedAssert _ | `UnwindTerminate]
                e ->
           acc
       (* Successful termination: a new summary can been inferred *)
       | (((Ok (ty, ret, sized), (st, forgotten)), witness), pcs) as path -> (
           match Summary.make ~ty ~sized ret witness st ~forgotten pcs with
           | Made summ -> ((ty, summ) :: summs, bugs)
           | Leaks (summ, live) ->
               (* A leak is not undefined behaviour: the path goes on without
                  what it leaked *)
               let summ = Option.(to_list @@ map (fun s -> (ty, s)) summ) in
               (summ @ summs, report ~live callee path :: bugs)
           | Gives_up reason ->
               let open Soteria in
               Stats.As_ctx.push_str Symex.StatKeys.give_up_reasons reason;
               acc)
       (* Unsuccessful termination: found a type unsoundness *)
       | path -> (summs, report callee path :: bugs))
