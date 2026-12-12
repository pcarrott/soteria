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

type fn =
  Summary.t list ->
  (Types.ty * Summary.Value.t, Error.with_trace, State.syn list) SM.Result.t

type t = { name : Types.name; fn : fn }

let name { name; _ } = name

(* The kind and the components of a value of type [ty] that is built from its
   components *)
let composite (ty : Types.ty) =
  Types.components ty
  |> Option.map @@ fun tys ->
     match ty with
     | TAdt { builtin = Some TBox; _ } -> (`Box, tys)
     | _ -> (`Tuple, tys)

(* Produces a value of type [ty], along with its witness as an argument, from
   the summaries [summs] of types [Types.leaves ty]. A reference points to a
   fresh place holding its pointee: these places are returned with the lifetimes
   of their references, along with the remaining summaries. *)
let rec produce (ty : Types.ty) summs =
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
      let** ptr = SM.box pointee v in
      let var = Witness.result src in
      let warg = Witness.{ ref_kind = Some ref_kind; value = src } in
      SM.Result.ok ((ptr, warg), places @ [ (r, pointee, (ptr, var)) ], summs)
  | None, _, summ :: summs ->
      let* v, src = Interp.run_producer summ in
      let warg = Witness.{ ref_kind = None; value = src } in
      SM.Result.ok ((v, warg), [], summs)
  | None, _, [] -> failwith "Expected a summary for each leaf"

and produce_list tys summs =
  match tys with
  | [] -> SM.Result.ok ([], [], summs)
  | ty :: tys ->
      let** value, places, summs = produce ty summs in
      let++ values, places', summs = produce_list tys summs in
      (value :: values, places @ places', summs)

let call (fun_decl : UllbcAst.fun_decl) summs =
  let* () = SM.with_call fun_decl in
  (* Check reference arguments and allocate values on heap *)
  let** args, arg_ptrs, _ =
    ListLabels.fold_left fun_decl.signature.inputs
      ~init:(SM.Result.ok ([], [], summs))
      ~f:(fun acc ty ->
        let** args, arg_ptrs, summs = acc in
        let** (arg, warg), places, summs = produce ty summs in
        let* () = SM.add_arg warg in
        SM.Result.ok (arg :: args, arg_ptrs @ places, summs))
  in
  let args = List.rev args in
  (* Symbolically execute the function call *)
  let++ ret = Interp.exec_fun fun_decl ~args in
  (ret, arg_ptrs)

let return drops copy ty summs wrapper =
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
        let++ () = Interp.exec_write drops copy ty ret rv src in
        places
    | _ -> SM.Result.ok []
  in
  (ret, arg_ptrs @ places)

(* The layouts of the type variables in the heap state [st] *)
let layouts st =
  Sptr.DecayMap.get_layouts (State.of_opt st).pointers
  |> Layout.Ctx.of_opt
  |> Layout.Ctx.syntactic_bindings
  |> List.of_seq

let branch drops copy lifetimes ty wrapper =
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
  let drop_ret () = Interp.exec_drop drops copy ty (`Value ret) in
  (* Drop the reference arguments. The witness cannot move a value that may
     borrow from itself: it is dropped in place, or forgotten in place when its
     drop cannot be run. *)
  let drop_ptrs ptrs =
    SM.Result.fold_list ptrs ~init:()
      ~f:(fun () (self_borrowed, (ty, ptr, var)) ->
        if not self_borrowed then
          Interp.exec_drop drops copy ty ~var (`Place ptr)
        else if Lifetimes.undroppable drops lifetimes ty then
          Interp.exec_forget_in_place ~var ty ptr
        else Interp.exec_drop_in_place drops ty ~var ptr)
  in
  (* The inferred safe value, whose validity has been checked, constrains the
     allocation information of its pointers. When implications between summaries
     can learn all of its variables, it is kept as is, so that its structure,
     and the locations of the blocks it points to, can be learned. Otherwise, it
     is tied to a fresh symbolic value, which can always be learned.

     This is decided for the whole value: a value that points to blocks of the
     heap but also holds a part that cannot be learned is tied to a fresh value,
     which hides the locations of its blocks, so implications that consume them
     fail. *)
  let assume_valid ty ret =
    (* The layouts of the type variables are learned before the value *)
    let* st = SM.get_heap () in
    let known = List.map snd (layouts st) in
    if Summary.Value.is_learnable ~known ret then
      let* () = SM.lift @@ Summary.Value.assume_valid ty ret in
      SM.Result.ok (ty, ret)
    else
      let* nondet = SM.lift @@ Summary.Value.nondet ty in
      let* () = SM.assume [ Summary.Value.sem_eq nondet ret ] in
      SM.Result.ok (ty, nondet)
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
                Interp.exec_drop drops copy ty ~var (`Value v))
          in
          move_out ~var v
        in
        List.concat
        @@ ListLabels.mapi tys ~f:(fun i ty ->
            List.map (move_out_of i) (learnable_parts ty))
  in
  (* Case 0: we learn from a part of the return value, and drop the rest *)
  let from_ret =
    learnable_parts ty
    |> List.map (fun move_out () ->
        (* The reference arguments are dropped after the parts of the return
           value that are not learned, as these may borrow from them *)
        let* var = SM.ret_var in
        let** ty, v = move_out ~var ret in
        let** () = drop_ptrs arg_ptrs in
        assume_valid ty v)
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
                 borrow from it, so they are dropped before its value is moved
                 out; the places dropped after it, which it may borrow from, are
                 dropped after the parts of it that are not learned *)
              let** () =
                let** () = drop_ret () in
                drop_ptrs (List.take i arg_ptrs)
              in
              let* () = SM.set_result var in
              let** v = SM.unbox ty ptr in
              (* Move out the relevant component of [v] for this branch *)
              let** ty, v = move_out ~var v in
              let** () = drop_ptrs (List.drop (i + 1) arg_ptrs) in
              assume_valid ty v))
  in
  SM.branches ((drop_all :: from_ret) @ from_ptrs)

(* Functions that [Lifetimes.make] rejects are not run *)
let make drops copy fun_decl : (t * Types.ty list) option =
  let open Option.Syntax in
  let+ lifetimes = Lifetimes.make drops fun_decl in
  let Types.{ inputs; output = ty; _ } = fun_decl.signature in
  (* The summaries are given for the leaves of the types *)
  let written_tys =
    match ty with TRef (_, ty, RMut) -> Types.leaves ty | _ -> []
  in
  let tys = written_tys @ List.concat_map Types.leaves inputs in
  let fn summs =
    let n = List.length written_tys in
    call fun_decl (List.drop n summs)
    |> return drops copy ty (List.take n summs)
    |> branch drops copy lifetimes ty
  in
  ({ name = fun_decl.item_meta.name; fn }, tys)

(* The type variables whose layout may not be zero-sized on the current path.
   Values of a type variable only lose their identity in memory on paths where
   its size is zero. *)
let sized_ty_vars () : Types.type_var_id list SM.t =
  let open Typed.Infix in
  let* st = SM.get_heap () in
  SM.lift
  @@ Rustsymex.fold_list ~init:[] (layouts st) ~f:(fun acc (id, size) ->
      Rustsymex.map
        (fun zero -> if zero then acc else id :: acc)
        (Rustsymex.assert_ (size ==@ Typed.Syntax.Usize.(0s))))

type place = At of Meta.span_data | In of Types.name

let pp_place ft = function
  | At loc ->
      (* A place is in the crate, so its range is stable *)
      Fmt.pf ft "at %a" Common.Charon_util.pp_span_data_with_range loc
  | In name -> Fmt.pf ft "in %a" Crate.pp_name name

type bug = {
  leak : bool;
  what : string;
  where : place;
  program : Witness.program;
}

let same_bug b b' = b.leak = b'.leak && b.where = b'.where

let pp_bug ft { leak; what; where; program } =
  Fmt.pf ft "%s %a, witnessed by:\n%a\n" what pp_place where
    (Witness.pp_program ~leak) program

(* A bug ends its path *)
let report name (((res, (state, _)), witness), pcs) =
  let leak, what, where, sized =
    match res with
    (* A call that terminates successfully is a bug only when it leaks *)
    | Compo_res.Ok (_, _, sized) -> (true, "Memory leak", In name, sized)
    | Missing _ -> (false, "Missing resource", In name, [])
    | Error (e, trace) ->
        (* An error is located by the innermost element of its trace in a file
           of the crate, or else in the function called *)
        let crate_name = (Crate.get_crate ()).name in
        let in_crate Soteria.Terminal.Call_trace.{ loc = Meta.{ file; _ }; _ } =
          file.crate_name = crate_name
        in
        let where =
          match List.last_opt (List.filter in_crate trace) with
          | Some { loc; _ } -> At loc
          | None -> In name
        in
        (false, Fmt.str "%a" Error.pp e, where, [])
  in
  let program = Witness.program ~sized ~pcs ~layouts:(layouts state) witness in
  { leak; what; where; program }

let exec ~fuel ({ fn; name } : t) summs =
  (* Symbolically execute the wrapped function call *)
  SM.Result.run
    (let** ty, ret = fn summs in
     (* Only the leak check needs the sized type variables *)
     let* sized =
       if (Config.get ()).ignore_leaks then SM.return [] else sized_ty_vars ()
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
           | Ok summ -> ((ty, summ) :: summs, bugs)
           | Error `MemoryLeak -> (summs, report name path :: bugs)
           | Error `UnwitnessableLeak ->
               Soteria.Stats.As_ctx.push_str
                 Soteria.Symex.StatKeys.give_up_reasons
                 "Leak beside a value of its type variable read from memory";
               acc
           | Error `Static ->
               Soteria.Stats.As_ctx.push_str
                 Soteria.Symex.StatKeys.give_up_reasons "Static in a summary";
               acc)
       (* Unsuccessful termination: found a type unsoundness *)
       | path -> (summs, report name path :: bugs))
