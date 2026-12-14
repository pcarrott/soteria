(** Builtins related to the default allocator.

    See https://doc.rust-lang.org/src/alloc/alloc.rs.html *)

open Svalue
open Typed
open Typed.Infix
open Typed.Syntax
open Common.Charon_util

type fn =
  | Alloc of { zeroed : bool }
  | Dealloc
  | Realloc
  | NoAllocShimIsUnstable
  | ErrorHandler

let fn_pats =
  [
    ("__rust_alloc", Alloc { zeroed = false });
    ("__rust_alloc_zeroed", Alloc { zeroed = true });
    ("__rust_dealloc", Dealloc);
    ("__rust_no_alloc_shim_is_unstable_v2", NoAllocShimIsUnstable);
    ("__rust_realloc", Realloc);
    ("__rust_alloc_error_handler", ErrorHandler);
  ]

module M (StateM : State.StateM.S) = struct
  open StateM
  open Syntax

  (** Expects [std::mem::Alignment] OR just an alignment as a bitvector. We
      accept both forms, because the optim stub for [alloc_impl] passes a raw
      alignment (this should be fixed).

      [std::mem::Alignment] is:
      {@rust[
        pub struct Alignment {
            _inner_repr_trick: AlignmentEnum,
        }
        enum AlignmentEnum {
            _Align1Shl0 = 1 << 0,
            ...
        }
      ]} *)
  let align_of_enum align =
    let discr =
      match%ty align with
      | TExtension (TTuple _) ->
          Typed.Adt.(discriminant_of (cast_enum (as_tuple1 align)))
      | TBitVector _ -> align
      | _ -> L.failwith "align_of_enum: expected enum or integer"
    in
    BV.cast_nonzero @@ Typed.cast_i Usize discr

  (** Runs [succeed] if an allocation of [size] bytes succeeds, and [fail] if it
      fails. The outcome of allocations of sizes between those that surely
      succeed and those that surely fail depends on the machine, so no witness
      could reproduce it: the path is not explored. *)
  let with_alloc size ~succeed ~fail =
    let config = Config.get () in
    if%sat size <=@ Typed.BitVec.usizei config.max_alloc_size then succeed ()
    else if%sat Typed.BitVec.usizei config.failing_alloc_size <@ size then
      fail ()
    else vanish ()

  let alloc ?(zeroed = false) args =
    let size, align =
      match args with
      | [ size; align ] -> (Typed.cast_i Usize size, align_of_enum align)
      | _ -> L.failwith "alloc: invalid arguments"
    in
    let max_size = Layout.max_value_z (Signed Isize) in
    let max_size = Typed.BitVec.usize max_size in
    (* Allocating zero bytes is undefined behaviour *)
    let* () =
      assert_
        (Usize.(0s) <@ size &&@ (Usize.(1s) <=@ align) &&@ (size <=@ max_size))
        `InvalidAlloc
    in
    with_alloc size
      ~succeed:(fun () -> State.alloc_untyped ~zeroed ~size ~align ())
      ~fail:(fun () -> ok (Typed.Ptr.null_f ()))

  let dealloc (fn_sig : Charon.Types.fun_sig) args =
    let ptr, size, align =
      match args with
      | [ ptr; size; align ] ->
          (ptr, Typed.cast_i Usize size, align_of_enum align)
      | _ -> L.failwith "dealloc: invalid arguments"
    in
    let* ptr =
      State.transmute ~from:(List.hd fn_sig.inputs) ~to_:unit_ptr ptr
    in
    let ptr = Typed.cast_ptr_f ptr in
    let ptr_in = Typed.Ptr.ptr_of ptr in
    let alloc_size, alloc_align = Typed.Ptr.allocation_info ptr_in in
    let* () =
      assert_ (alloc_align ==?@ align &&@ (alloc_size ==?@ size)) `InvalidFree
    in
    let+ () = State.free ~heap:true ptr in
    Typed.Adt.unit

  let realloc (fn_sig : Charon.Types.fun_sig) args =
    let ptr, old_size, align, size =
      match args with
      | [ ptr; old_size; align; size ] ->
          ( ptr,
            Typed.cast_i Usize old_size,
            align_of_enum align,
            Typed.cast_i Usize size )
      | _ -> L.failwith "realloc: invalid arguments"
    in
    let* ptr =
      State.transmute ~from:(List.hd fn_sig.inputs) ~to_:unit_ptr ptr
    in
    let ptr = Typed.cast_ptr_f ptr in
    let ptr_in = Typed.Ptr.ptr_of ptr in
    let prev_size, prev_align = Typed.Ptr.allocation_info ptr_in in
    let* () =
      assert_
        (prev_align ==?@ align &&@ (prev_size ==?@ old_size))
        `InvalidAlloc
    in
    (* Reallocating to zero bytes is undefined behaviour *)
    let* () = assert_ (Usize.(0s) <@ size) `InvalidAlloc in
    (* On failure, the block is left as it is *)
    with_alloc size
      ~fail:(fun () -> ok (Typed.Ptr.null_f ()))
      ~succeed:(fun () ->
        let* new_ptr = State.alloc_untyped ~zeroed:false ~size ~align () in
        let copy_size = BV.min ~signed:false size prev_size in
        let* () =
          State.copy_nonoverlapping ~src:ptr ~dst:new_ptr ~size:copy_size
        in
        let+ () = State.free ~heap:true ptr in
        Typed.as_any new_ptr)

  let no_alloc_shim_is_unstable _ = ok Typed.Adt.unit
  let error_handler _ = error `InvalidAlloc

  let[@inline] fn_to_stub fn_sig = function
    | Alloc { zeroed } -> alloc ~zeroed
    | Dealloc -> dealloc fn_sig
    | NoAllocShimIsUnstable -> no_alloc_shim_is_unstable
    | Realloc -> realloc fn_sig
    | ErrorHandler -> error_handler
end
