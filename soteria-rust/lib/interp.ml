open Rustsymex
open Charon
open Common
open Charon_util
open Svalue
open Typed.Syntax
open Typed.Infix
module T = Typed.T
module BV = Typed.BV

module Make (StateImpl : State.S) = struct
  module StateM = State.StateM.Make (StateImpl)
  module Core = Builtins.Core.M (StateM)
  module Std_funs = Builtins.Eval.M (StateM)

  exception Unsupported of (string * Meta.span_data)

  open StateM
  open Syntax

  type 'a t = ('a, Store.t) StateM.t
  type 'err fun_exec = Typed.(T.any t) list -> (Typed.(T.any t), unit) StateM.t

  (** The pointer a place was created from, and the type it was created at.
      {b A place must be aligned for that type}, not for the accessed subplace
      (we trust projections to be well-aligned). This enables accesses to
      [repr(packed)] ADTs without misaligned errors. *)
  type align_root = (Typed.T.sptr_f Typed.t * Types.ty) option

  type lazy_ptr =
    | Store of Store.Place.t
    | Heap of Typed.T.sptr_f Typed.t * align_root

  let pp_lazy_ptr ft = function
    | Store sp -> Fmt.pf ft "store(%a)" Store.Place.pp sp
    | Heap (ptr, _) -> Fmt.pf ft "heap(%a)" Typed.ppa ptr

  (** Spills a local variable onto the heap *)
  let get_variable_ptr var_id =
    let* store = get_env () in
    let binding = Store.find var_id store in
    match binding.kind with
    | Stackptr ptr ->
        [%l.debug
          "Variable %a has pointer %a" Expressions.pp_var_id var_id Typed.ppa
            ptr];
        ok ptr
    | Unowned ptr -> ok ptr
    | Dead -> error `DeadVariable
    | Uninit | Value _ -> (
        let* zst_dangling = Sptr.dangling_if_zst binding.ty in
        match zst_dangling with
        | Some ptr -> ok (Typed.Ptr.of_ptr_t ptr)
        | None ->
            (* The locals of a global's initialiser keep the global's kind, as
               the global may point to them *)
            let*^ kind = Rustsymex.get_alloc_kind () in
            let kind : Alloc_kind.t = if kind = Heap then Stack else kind in
            let* ptr =
              with_alloc_kind ~kind @@ fun () -> State.alloc_ty binding.ty
            in
            let* () =
              match binding.kind with
              | Value v -> State.store ptr binding.ty v
              | _ -> ok ()
            in
            let+ () = map_env (Store.declare_ptr var_id ptr) in
            [%l.debug
              "Variable %a spilled to pointer %a" Expressions.pp_var_id var_id
                Typed.ppa ptr];
            ptr)

  (** [alloc_stack locals args] Allocates stack space for the locals in
      [locals], and initializes the arguments with [args]. Returns a list of
      protected pointers that need to be unprotected at the end of the function.
  *)
  let alloc_stack (locals : GAst.locals) args =
    if List.compare_length_with args locals.arg_count <> 0 then
      L.failwith
        "Function called with wrong arg count, should have been caught before";

    let* () =
      map_env @@ fun store ->
      (* create a store with all types *)
      List.fold_left
        (fun st (local : GAst.local) ->
          Store.reserve local.index local.local_ty st)
        store locals.locals
      (* the return type is always allocated (but uninitialised) *)
      |> Store.declare_uninit Expressions.LocalId.zero
    in

    (* store the arguments *)
    let arg_locals = List.sub ~from:1 ~len:locals.arg_count locals.locals in
    Iter.of_list_combine arg_locals args
    |> fold_iter ~init:[] ~f:(fun acc ((local : GAst.local), value) ->
        let* ty = Layout.normalise local.local_ty in
        if Layout.is_dst ty then
          let value = Typed.cast_ptr_f value in
          let+ () = map_env (Store.declare_unowned local.index value) in
          acc
        else
          let* value, protected' =
            Value_codec.ref_tys_in ty value ~init:acc ~f:(fun acc ptr_ty ptr ->
                let+ ptr' = State.borrow ~protect:true ptr ptr_ty in
                let pointee = Charon_util.get_pointee ptr_ty in
                (ptr', (ptr', pointee) :: acc))
          in
          let+ () = map_env (Store.declare_value local.index value) in
          protected')

  (** [dealloc_stack ?protected_address store protected st] Deallocates the
      locations in [st] used for the variables in [store]; if
      [protected_address] is provided, will not deallocate that location (this
      is used e.g. for globals, that return a &'static reference). Will also
      remove the protectors from the pointers [protected] that were given at the
      function's entry. *)
  let dealloc_stack ?protected_address protected =
    let* () =
      iter_list protected ~f:(fun (ptr, ty) -> State.unprotect ptr ty)
    in
    let* store = get_env () in
    let*^ alloc_kind = Rustsymex.get_alloc_kind () in
    (* The locals of a constant's initialiser are constant allocations, that
       must outlive it as the constant may point to them. *)
    if [%matches? (Const _ : Alloc_kind.t)] alloc_kind then ok ()
    else
      iter_iter (Store.iter_bindings store) ~f:(fun (_, binding) ->
          match (binding.kind, protected_address) with
          | (Dead | Uninit | Value _ | Unowned _), _ -> ok ()
          | Stackptr ptr, None -> State.free ptr
          | Stackptr fptr, Some protect ->
              let ptr = Typed.Ptr.ptr_of fptr in
              if%sat Typed.Ptr.have_same_provenance ptr protect then ok ()
              else State.free fptr)

  let resolve_fn_ptr (fn : Types.fn_ptr) : Fun_kind.t t =
    let open Fun_kind in
    match fn.kind with
    | Fun id -> ok (Real { id; generics = fn.generics })
    | TraitMethod (tref, method_id) -> (
        let* tref = Poly.subst_tref tref in
        let trait_ref = tref.trait_decl_ref in
        let* timplref =
          match tref.kind with
          | TraitImpl timpl -> ok (`Impl timpl)
          | Clause (Free _, _) -> (
              let trait_decl = Crate.get_trait_decl trait_ref in
              match trait_decl.item_meta.lang_item with
              | Some RustcLangItemDestruct -> (
                  (* In compositional mode, the values of type variables are
                     opaque, and owned by the state until they are dropped *)
                  match (trait_ref.generics.types, Config.get_mode ()) with
                  | [ TVar (Free id) ], Compositional ->
                      ok (`Synth (DropOpaque id))
                  | _ -> ok (`Synth GenericDropInPlace))
              | Some _ | None ->
                  not_impl "trait call %a::%s on generic" Crate.pp_name
                    trait_decl.item_meta.name
                    (Crate.get_method_name tref method_id))
          | BuiltinOrAuto (BuiltinNoopDestruct, _, _, _) ->
              ok (`Synth GenericDropInPlace)
          | _ ->
              not_impl "Unexpected tref kind, got: %a" Types.pp_trait_ref_kind
                tref.kind
        in
        match timplref with
        | `Synth kind -> ok (Synthetic kind)
        | `Impl timplref -> (
            let timpl = Crate.get_trait_impl timplref in
            (* [get_trait_impl] and [get_trait_decl] already substitute the
               generics of the item: substituting them again would capture the
               free variables of the caller. *)
            let instantiate =
              Substitute.(
                apply_args_to_binder fn.generics
                  st_substitute_visitor#visit_fun_decl_ref)
            in
            match
              Types.TraitMethodId.Map.find_opt method_id timpl.methods
              |> Option.map instantiate
            with
            | Some fn -> ok (Real fn)
            | None -> (
                (* get the default method *)
                let trait_decl = Crate.get_trait_decl trait_ref in
                let subst_self =
                  Substitute.(
                    subst_free_vars
                      { empty_free_sb_subst with tr_sb_self = tref.kind })
                in
                match
                  GAstUtils.lookup_trait_decl_method_ref trait_decl method_id
                  |> Option.map (fun m ->
                      Substitute.st_substitute_visitor#visit_binder
                        Substitute.st_substitute_visitor#visit_fun_decl_ref
                        subst_self m.TypesUtils.item_binder_value
                      |> instantiate)
                with
                | Some fn -> ok (Real fn)
                | None ->
                    not_impl "Could not resolve trait method %a#%a"
                      Crate.pp_trait_impl_ref timplref Types.pp_trait_method_id
                      method_id)))

  let rec resolve_constant (const : Types.constant_expr) :
      Typed.([> T.any ] t) t =
    let* const = Poly.subst_constant_expr const in
    match const.kind with
    | CInteger scalar -> ok (BV.of_scalar scalar)
    | CBool b -> ok (BV.of_bool (Typed.of_bool b))
    | CChar c -> ok (BV.u32i (Uchar.to_int c))
    | CFloat { float_value; float_ty; _ } ->
        ok (Typed.Float.mk float_ty float_value)
    | CStr str -> Core.string_to_ptr str
    | CByteStr str ->
        let str = List.to_seq str |> Seq.map Char.chr |> String.of_seq in
        Core.string_to_ptr str
    | CFnDef _ -> ok Typed.Adt.unit
    | CPtrNoProvenance v -> ok (Typed.Ptr.of_address_f (BV.usize v))
    | CArray cs ->
        let+ vals = map_list cs ~f:resolve_constant in
        let elem_ty = Layout.index_ty const.ty in
        Typed.Adt.mk_array elem_ty (Iarray.of_list vals)
    | CAdt (None, fields) ->
        let+ vals = map_list fields ~f:resolve_constant in
        Typed.Adt.mk_tuple vals
    | CAdt (Some var, fields) ->
        let adt = ty_as_adt const.ty in
        let+ vals = map_list fields ~f:resolve_constant in
        Typed.Adt.mk_enum adt var vals
    (* FIXME: this is hacky, but until we get proper monomorphisation this isn't
       too bad *)
    | CTraitConst (tref, const_id) -> (
        let* tref = Poly.subst_tref tref in
        match tref.kind with
        | TraitImpl implref ->
            let timpl = Crate.get_trait_impl implref in
            let global = Types.AssocConstId.Map.find const_id timpl.consts in
            let* glob_ptr = resolve_global global in
            let glob = Crate.get_global global.id in
            State.load glob_ptr glob.ty
        | _ -> (
            (* We can't resolve a concrete impl (e.g. the trait is only known
               via a clause or an auto trait); fall back to the default value
               declared in the trait, if any. *)
            let trait_decl = Crate.get_trait_decl tref.trait_decl_ref in
            let assoc =
              Types.AssocConstId.Map.find const_id trait_decl.consts
            in
            match assoc.default with
            | Some global ->
                let* glob_ptr = resolve_global global in
                let glob = Crate.get_global global.id in
                State.load glob_ptr glob.ty
            | None ->
                not_impl "unsupported trait const: %s in %a for %a" assoc.name
                  Crate.pp_trait_ref tref Crate.pp_trait_decl_ref
                  tref.trait_decl_ref))
    | CRawMemory bytes ->
        (* This whole function is a bit complicated, due to the fact we don't supprt
           pointer chunks, meaning we need to do a best-effort reconstruction of the
           full pointers from the pointer bytes. *)
        (* First, we iterate over the bytes and try to group up the pointers *)
        let bytes = List.mapi (fun i b -> (i, b)) bytes in
        let last, blocks =
          List.fold_left
            (fun (curr, blocks) (i, (byte : Types.byte)) ->
              match (curr, byte) with
              | None, Uninit -> (None, blocks)
              | None, Value b -> (None, `Byte (BV.u8i b, i) :: blocks)
              | None, Provenance { provenance; offset; index = from_ } ->
                  (Some ((provenance, offset), from_, i), blocks)
              | ( Some (p, from_, ofs),
                  Provenance { provenance; offset; index = idx } ) ->
                  let p' = (provenance, offset) in
                  (* if different provenance or non-contiguous, stop *)
                  if
                    (not
                       (Types.equal_global_provenance (fst p) (fst p')
                       && Values.equal_integer_value (snd p) (snd p')))
                    || idx <> from_ + (i - ofs)
                  then
                    (Some (p', idx, i), `Ptr (p, from_, i - ofs, ofs) :: blocks)
                  else (Some (p, from_, ofs), blocks)
              | Some (p, from_, ofs), Value b ->
                  ( None,
                    `Byte (BV.u8i b, i)
                    :: `Ptr (p, from_, i - ofs, ofs)
                    :: blocks )
              | Some (p, from_, ofs), Uninit ->
                  (None, `Ptr (p, from_, i - ofs, ofs) :: blocks))
            (None, []) bytes
        in
        let blocks =
          match last with
          | None -> blocks
          | Some (p, from_, ofs) ->
              `Ptr (p, from_, List.length bytes - ofs, ofs) :: blocks
        in
        (* Map the smaller blocks to actual rust values, ie. pointers or
           integers *)
        let ptr_size = Crate.pointer_size () in
        let ptr_of_provenance
            ((prov, offset) : Types.global_provenance * Values.integer_value) :
            Typed.(T.sptr_f t) t =
          if not (Z.equal (Charon_util.z_of_scalar offset) Z.zero) then
            not_impl "Pointer with non-zero offset in RawMemory"
          else
            match prov with
            | ProvGlobal g -> resolve_global g
            | ProvFunction (f, _) ->
                let* fn = resolve_fn_ptr f in
                State.declare_fn fn
            | ProvTypeId _ -> not_impl "TypeId provenance in RawMemory"
        in
        let open Typed in
        let* blocks =
          map_list blocks ~f:(fun block ->
              match block with
              | `Byte (b, ofs) ->
                  let offset = BV.usizei ofs in
                  let size = BV.usizeinz (size_of_int b / 8) in
                  let b = Typed.((b : T.sint t :> T.scalar t)) in
                  ok ({ value = Scalar b; offset; size } : Typed.block)
              | `Ptr (p, from_, size, ofs) ->
                  let* ptr = ptr_of_provenance p in
                  let ptr = Typed.Ptr.ptr_of ptr in
                  let+ value =
                    if from_ = 0 && size = ptr_size then
                      ok (Typed.Ptr.of_ptr_t ptr)
                    else
                      let+ ptr_int = Sptr.decay ptr in
                      BV.extract (from_ * 8) ((from_ + size) * 8) ptr_int
                  in
                  let offset = BV.usizei ofs in
                  let size = BV.usizeinz size in
                  { value = Scalar value; offset; size })
        in
        (* let the value decoder handle it *)
        State.transmute_raw ~to_:const.ty blocks
    | CGlobal glob ->
        let* ptr = resolve_global glob in
        State.load ptr const.ty
    | CVar (Free id) -> State.lookup_const_generic id const.ty
    | CVar (Bound _) -> L.failwith "Unbound const generic expression"
    | CRef (expr, meta) | CPtr (_, expr, meta) -> (
        (* HACK: ideally Charon shouldn't have ref constants, those are entirely
           separate allocations :/ *)
        let* meta =
          match meta with
          | None -> ok None
          | Some meta ->
              map Option.some
              @@ resolve_unsizing_metadata
                   ~help:(fun () -> "happened when resolving a constant")
                   meta
        in
        let rec resolve_global_place (place : Types.global_place) =
          match place.global_place_kind with
          | GlobalPlaceGlobal (ProvGlobal glob) ->
              let+ ptr = resolve_global glob in
              Typed.Ptr.ptr_of ptr
          | GlobalPlaceProjection (base, CProjIndex idx) ->
              let* ptr = resolve_global_place base in
              Sptr.offset ~check_signed:true ~ty:place.global_place_ty
                (BV.usize (z_of_scalar idx))
                ptr
          | _ -> not_impl "unsupported constant place"
        in
        match expr.global_place_kind with
        | GlobalPlaceGlobal (ProvGlobal _) | GlobalPlaceProjection _ ->
            let+ ptr = resolve_global_place expr in
            Typed.Ptr.mk_ptr_f_opt ptr meta
        | GlobalPlaceGlobal (ProvFunction _ | ProvTypeId _) ->
            not_impl "unsupported constant place"
        | GlobalPlaceValue expr ->
            let* v = resolve_constant expr in
            let@ () = with_alloc_kind ~kind:AnonConst in
            let* ptr = State.alloc_ty expr.ty in
            let+ () = State.store ptr expr.ty v in
            Typed.Ptr.mk_ptr_f_opt (Typed.Ptr.ptr_of ptr) meta)
    | CCall (ptr, args) ->
        let* args = map_list args ~f:resolve_constant in
        let* fn = resolve_fn_ptr ptr in
        let* trace = get_trace () in
        let loc = Option.get trace.loc in
        with_extra_call_trace ~loc ~msg:"Resolving constant"
        @@ with_env ~env:()
        @@ exec_fun fn args
    | CFnPtr fn_ptr ->
        let* fn = resolve_fn_ptr fn_ptr in
        State.declare_fn fn
    | CVTableRef tref -> (
        let* tref = Poly.subst_tref tref.binder_value in
        match tref.kind with
        | TraitImpl implref ->
            let trait_impl = Crate.get_trait_impl implref in
            let* global =
              match trait_impl.vtable with
              | VTableInstance global -> ok global
              | NotDynCompatible ->
                  L.failwith "vtable for non dyn-compatible trait"
              | Lazy -> L.failwith "reached an unreachable vtable?"
              | UnknownVTable msg -> not_impl "unknown vtable: %s" msg
            in
            let+ ptr = resolve_global global in
            Typed.as_any ptr
        | _ ->
            not_impl "vtable reference on a non-impl trait ref: %a"
              Crate.pp_constant_expr const)
    | CTypeId ty ->
        let* id = State.type_id ty in
        State.transmute ~from:(TScalar (TInteger (Unsigned U128))) ~to_:const.ty
          id
    | CCast (expr, kind) ->
        let* v = resolve_constant expr in
        eval_cast ~from_ty:expr.ty kind v
    | CSizeOf ty -> Layout.size_of ty
    | CAlignOf ty -> Layout.align_of ty
    | COffsetOf (tref, variant, field) ->
        let variant = Option.value variant ~default:Types.VariantId.zero in
        let field = Types.FieldId.to_int field in
        let ty : Types.ty = TAdt tref in
        let+ layout = Layout.layout_of ty in
        let fields =
          Layout.Fields_shape.shape_for_variant variant layout.fields
        in
        Typed.as_any @@ Layout.Fields_shape.offset_of field fields
    | CDiscriminant (ty, var) ->
        let variants = Crate.as_enum ty in
        let variant = Types.VariantId.nth variants var in
        ok (BV.of_scalar variant.discriminant)
    | COpaque msg ->
        not_impl "opaque constant: %s; something went wrong in the frontend" msg
    | CExternSymbol name
      when List.mem name Builtins.Extern.System.unlinked_weak_symbols ->
        ok (Typed.Ptr.null_f ())
    | CExternSymbol name -> not_impl "extern symbol constant: %s" name
    | CRepeat (value, count, _) ->
        let* value = resolve_constant value in
        let+ len =
          of_opt_not_impl "array is too large to build"
            (Z.to_int_opt (z_of_constant_expr count))
        in
        let elem_ty = Layout.index_ty const.ty in
        Typed.Adt.mk_array elem_ty (Iarray.init len (fun _ -> value))

  (** Resolves a place to a pointer *)
  and resolve_place place = map fst @@ resolve_place_rooted place

  (** Resolves a place to a pointer, along with the alignment requirement it
      inherits from the pointer it was created from (see {!align_root}). *)
  and resolve_place_rooted (place : Expressions.place) :
      (Typed.([> T.sptr_f ] t) * align_root) t =
    match place.kind with
    (* Just a local *)
    | PlaceLocal v ->
        let+ ptr = get_variable_ptr v in
        (ptr, None)
    (* Just a global *)
    | PlaceGlobal g ->
        let+ ptr = resolve_global g in
        (ptr, None)
    (* Dereference a pointer *)
    | PlaceProjection (base, Deref) ->
        (* read the pointer value of [base] without spilling it to the heap *)
        let* loc = resolve_place_lazy base in
        let* ptr = load_lazy loc base.ty in
        [%l.debug "Dereferencing %a of %a" Typed.ppa ptr pp_ty base.ty];
        let ptr = Typed.cast_ptr_f ptr in
        (* dereferencing is what gives a place its alignment requirement *)
        ok (ptr, Some (ptr, get_pointee base.ty))
    (* The metadata of a pointer type is just the second part of the pointer *)
    | PlaceProjection (base, PtrMetadata) ->
        let* ptr, root = resolve_place_rooted base in
        let* () = State.fake_read ptr base.ty in
        let ptr = Typed.Ptr.ptr_of ptr in
        [%l.debug
          "Projecting metadata of pointer %a for %a" Typed.ppa ptr pp_ty base.ty];
        let+ ptr' =
          Sptr.offset ~check_signed:true
            ~ty:(TScalar (TInteger (Unsigned Usize)))
            Usize.(1s)
            ptr
        in
        (Typed.Ptr.of_ptr_t ptr', root)
    | PlaceProjection (base, Field (variant, field)) ->
        let* ptr, root = resolve_place_rooted base in
        [%l.debug
          "Projecting field %a for %a" Types.pp_field_id field Typed.ppa ptr];
        let field = Types.FieldId.to_int field in
        let* layout = Layout.layout_of base.ty in
        let fields =
          match variant with
          | Some variant ->
              Layout.Fields_shape.shape_for_variant variant layout.fields
          | None -> layout.fields
        in
        let off = Layout.Fields_shape.offset_of field fields in
        let* place_ty = Layout.normalise place.ty in
        let ptr_in = Typed.Ptr.ptr_of ptr in
        let* off =
          if not (Layout.is_dst place_ty) then ok off
          else
            let+ _, align = State.size_and_align_of_val place_ty ptr in
            let align = Layout.packed_align base.ty align in
            Layout.size_to_fit ~size:off ~align
        in
        let+ ptr_in' = Sptr.offset ~check_signed:true off ptr_in in
        [%l.debug
          "Projecting ADT field %d, with pointer %a to pointer %a" field Sptr.pp
            ptr Typed.ppa ptr_in'];
        (Typed.Ptr.with_ptr ptr ptr_in', root)
    | PlaceProjection (base, ProjIndex (idx, from_end)) ->
        let* ptr, root = resolve_place_rooted base in
        let* pointee = Layout.normalise base.ty in
        let* len, _ = len_of_indexable ~ptr ~pointee in
        let ptr = Typed.Ptr.ptr_of ptr in
        let* idx = eval_operand idx in
        let len = Typed.cast_i Usize len and idx = Typed.cast_i Usize idx in
        let idx = if from_end then len -!@ idx else idx in
        let* () =
          assert_ (Usize.(0s) <=$@ idx &&@ (idx <$@ len)) `OutOfBounds
        in
        let+ ptr' = Sptr.offset ~check_signed:true ~ty:place.ty idx ptr in
        [%l.debug
          "Projected %a, index %a, to pointer %a" Sptr.pp ptr Typed.ppa idx
            Typed.ppa ptr'];
        (Typed.Ptr.of_ptr_t ptr', root)
    | PlaceProjection (base, Subslice (from, to_, from_end)) ->
        let* ptr, root = resolve_place_rooted base in
        let* pointee = Layout.normalise base.ty in
        let* len, ty = len_of_indexable ~ptr ~pointee in
        let ptr = Typed.Ptr.ptr_of ptr in
        let* from = eval_operand from in
        let* to_ = eval_operand to_ in
        let from = Typed.cast_i Usize from in
        let to_ = Typed.cast_i Usize to_ in
        let len = Typed.cast_i Usize len in
        let to_ = if from_end then len -!@ to_ else to_ in
        let* () =
          assert_
            (Usize.(0s) <=$@ from &&@ (from <=$@ to_) &&@ (to_ <=$@ len))
            `OutOfBounds
        in
        let+ ptr' = Sptr.offset ~check_signed:true ~ty from ptr in
        let slice_len = to_ -!@ from in
        [%l.debug
          "Projected %a, slice %a..%a%s, to pointer %a, len %a" Typed.ppa ptr
            Typed.ppa from Typed.ppa to_
            (if from_end then "(from end)" else "")
            Typed.ppa ptr' Typed.ppa slice_len];
        (Typed.Ptr.mk_ptr_f ptr' slice_len, root)
    | PlaceProjection (base, Offset (bytes, in_bounds, ty, _)) ->
        let* ptr, _ = resolve_place_rooted base in
        let check_signed =
          if in_bounds then
            Some
              (Layout.is_signed
                 (TypesUtils.ty_as_scalar (type_of_operand bytes)))
          else None
        in
        let* bytes = eval_operand bytes in
        let+ ptr' =
          Sptr.offset ?check_signed (Typed.cast_i Usize bytes)
            (Typed.Ptr.ptr_of ptr)
        in
        [%l.debug
          "Projected %a, offset %a, to pointer %a" Typed.ppa ptr Typed.ppa bytes
            Sptr.pp ptr'];
        let ptr' = Typed.Ptr.of_ptr_t ptr' in
        (* like a dereference, the offset place must be aligned for its type *)
        (ptr', Some (ptr', ty))

  (* The length of an array or slice being indexed; used to bound-check. *)
  and len_of_indexable ~ptr ~pointee =
    match (pointee : Types.ty) with
    | TArray (ty, len, _) ->
        let+ len = resolve_constant len in
        (Typed.cast_i Usize len, ty)
    | TSlice (ty, _) -> ok (Typed.Ptr.len_meta ptr, ty)
    | _ -> L.failwith "Index projection: unexpected type"

  (** Tries converting a Charon (possibly dynamic) place into a store (known
      statically) place. Returns [None] if the place is not supported on the
      store, and must be resolved to a heap pointer. We do this inside the
      interpreter rather than in {!module-Store} so we can evaluate operands,
      improving the hit-rate of the store. *)
  and build_store_place (origin : Expressions.place) :
      (Store.Place.t, _) StateM.OptionM.t =
    let open StateM.OptionM in
    let open Syntax in
    match origin.kind with
    | PlaceLocal v -> ok Store.Place.{ kind = Local v; origin }
    | PlaceProjection (base, Field (variant, field)) ->
        (* we never go through unions, as they apply transmutations that require
           a heap access to be calculated. *)
        let* ty = Layout.normalise base.ty in
        let adt = ty_as_adt ty in
        let*^ () = Option.of_bool (not (Crate.is_union adt)) in
        let++ base = build_store_place base in
        Store.Place.{ kind = Field (base, variant, field); origin }
    | PlaceProjection (base, PtrMetadata) ->
        let* pointee = Layout.normalise (get_pointee base.ty) in
        let++ base = build_store_place base in
        Store.Place.{ kind = Metadata (base, Layout.dst_kind pointee); origin }
    | PlaceProjection (base, ProjIndex (idx, from_end)) ->
        let** base_sp = build_store_place base in
        let* idx = eval_operand idx in
        let idx = Typed.cast_i Usize idx in
        let** len =
          match base.ty with
          | TArray (_, len, _) -> lift @@ resolve_constant len
          | _ -> none ()
        in
        let len = Typed.cast_i Usize len in
        let idx = if from_end then len -!@ idx else idx in
        (* only a concrete index can be navigated within a value; a symbolic
           index decays to a heap location *)
        let*^ z = BV.to_z idx in
        let* () =
          assert_ (Usize.(0s) <=$@ idx &&@ (idx <$@ len)) `OutOfBounds
        in
        ok Store.Place.{ kind = Index (base_sp, Z.to_int z); origin }
    | _ -> none ()

  and resolve_place_lazy (place : Expressions.place) : lazy_ptr t =
    let* sp = build_store_place place in
    match sp with
    | Some sp ->
        (* we compute the layout here in case of a layout error *)
        let+ _ = Layout.layout_of place.ty in
        Store sp
    | None ->
        let+ ptr, root = resolve_place_rooted place in
        Heap (ptr, root)

  (** Given a lazy pointer, attempts performing a fallible operation [store]
      using the store. If the lazy pointer actually points to the heap, or if
      the operation fails (returns [None]), uses [heap] instead. Pointer
      alignment is checked before [heap] is called, so it is safe to skip
      subsequent alignment checks through this pointer. *)
  and try_lazy :
      'a.
      store:(Store.Place.t -> Store.t -> 'a option t) ->
      heap:(Typed.(T.sptr_f t) -> 'a t) ->
      lazy_ptr ->
      'a t =
   fun ~store ~heap loc ->
    let heap (ptr, root) =
      (* Now that we know a heap access is going to happen, check root align *)
      let* () =
        match root with
        | None -> ok ()
        | Some (root_ptr, root_ty) -> Sptr.check_aligned root_ptr root_ty
      in
      heap ptr
    in
    match loc with
    | Heap (ptr, root) -> heap (ptr, root)
    | Store sp -> (
        let* s = get_env () in
        let* res_opt = store sp s in
        match res_opt with
        | Some res -> ok res
        | None -> bind heap @@ resolve_place_rooted sp.origin)

  and load_lazy loc ty : Typed.([> T.any ] t) t =
    Soteria.Stats.As_ctx.incr StatKeys.load_accesses;
    try_lazy loc
      ~heap:(fun ptr -> State.load ~ignore_align:true ptr ty)
      ~store:(fun sp store ->
        match Store.try_load sp store with
        | Some (Value v) ->
            Soteria.Stats.As_ctx.incr StatKeys.loads_from_store;
            ok (Some v)
        | Some Uninit -> (
            Soteria.Stats.As_ctx.incr StatKeys.loads_from_store;
            let* dangling = Sptr.dangling_if_zst ty in
            match dangling with
            | Some d -> OptionM.lift @@ State.load (Typed.Ptr.of_ptr_t d) ty
            | None -> error `UninitializedMemoryAccess)
        | _ -> ok None)

  and store_lazy loc ty v : unit t =
    let open OptionM.Syntax in
    [%l.info "Assigning %a <- %a" pp_lazy_ptr loc Typed.ppa v];
    try_lazy loc
      ~heap:(fun ptr -> State.store ~ignore_align:true ptr ty v)
      ~store:(fun sp store ->
        let*^ new_store = Store.try_store sp store v in
        OptionM.lift @@ set_env new_store)

  and resolve_unsizing_metadata ?help ?(prev : Typed.([< T.sptr_f ] t) option)
      (meta : Types.unsizing_metadata) : Typed.(T.ptr_meta t) t =
    match meta with
    | MetaLength length ->
        let+ len = resolve_constant length in
        Typed.cast_i Usize len
    | MetaVTable (_, const) ->
        let+ ptr = resolve_constant const in
        Typed.Ptr.ptr_of @@ Typed.cast_ptr_f ptr
    | MetaVTableUpcast fields ->
        let prev = Option.get ~msg:"VTable upcast with no pointer?" prev in
        fold_list fields ~init:(Typed.Ptr.vtable_meta prev) ~f:(fun vt field ->
            let idx = Types.FieldId.to_int field in
            let* vt_addr =
              Sptr.offset ~check_signed:true ~ty:unit_ptr (BV.usizei idx) vt
            in
            let+ vt = State.load (Typed.Ptr.of_ptr_t vt_addr) unit_ptr in
            Typed.Ptr.ptr_of @@ Typed.cast_ptr_f vt)
        |> map (fun v -> (v :> Typed.(T.ptr_meta t)))
    | MetaUnsizeClause _ | MetaCoerceUnsizedClause _ -> (
        match help with
        | None -> not_impl "unknown unsizing metadata"
        | Some help -> not_impl "unknown unsizing metadata: %s" (help ()))

  and resolve_discriminant (place : Expressions.place) =
    let* layout = Layout.layout_of place.ty in
    let* () = assert_not layout.uninhabited (`RefToUninhabited place.ty) in
    if Option.is_some_and Crate.is_enum (ty_as_adt_opt place.ty) then
      let open OptionM in
      let open Syntax in
      let* loc = resolve_place_lazy place in
      try_lazy loc
        ~heap:(fun ptr ->
          State.load_discriminant ~ignore_align:true ptr place.ty)
        ~store:(fun sp store ->
          let*^ v = Store.try_load sp store in
          match v with
          | Value enum -> ok (Typed.Adt.discriminant_of (Typed.cast_enum enum))
          | Uninit -> (
              let* dangling = Sptr.dangling_if_zst sp.origin.ty in
              match dangling with
              | Some d ->
                  OptionM.lift
                  @@ State.load_discriminant (Typed.Ptr.of_ptr_t d) place.ty
              | None -> error `UninitializedMemoryAccess)
          | _ -> none ())
      (* If a type doesn't have variants, return 0.
         https://doc.rust-lang.org/std/intrinsics/fn.discriminant_value.html *)
    else ok U8.(0s)

  (** Resolve a function operand, returning a callable symbolic function to
      execute it. It also returns the types expected of the function, which is
      needed to load the first argument of a dyn method call.

      This function also handles validating the call; given the input types it
      will be called with and the output type expected, it will make sure these
      are the right types and in the right amount.

      The arguments must be passed, as for calls on [&dyn Trait] types the first
      argument holds the VTable pointer. *)
  and resolve_function ~in_tys ~out_ty :
      GAst.fn_operand -> ('err fun_exec * Types.name option * Types.fun_sig) t =
    let validate_call ?(is_dyn = false) (fn : Types.fun_decl_ref) =
      let fn = Crate.get_fun fn.id in
      let rec check_tys l r =
        match (l, r) with
        | [], [] -> ok ()
        | ty1 :: l, ty2 :: r ->
            let* compatible = Layout.is_abi_compatible ty1 ty2 in
            if%sat compatible then check_tys l r
            else error (`InvalidFnArgTys (ty1, ty2))
        | _ ->
            error
              (`InvalidFnArgCount
                 (List.length in_tys, List.length fn.signature.inputs))
      in
      (* a bit hacky, but we don't want to compare the dyn parameter with the
         expected input; the mismatch is intended here. *)
      let in_tys, sig_ins =
        if is_dyn then (List.tl in_tys, List.tl fn.signature.inputs)
        else (in_tys, fn.signature.inputs)
      in
      check_tys (out_ty :: in_tys) (fn.signature.output :: sig_ins)
    in
    let perform_call :
        Fun_kind.t -> ('a fun_exec * Types.name option * Types.fun_sig) t =
      function
      | Synthetic _ as fn -> ok (exec_fun fn, None, mk_sig in_tys out_ty)
      | Real fn_decl as fn ->
          let fundef = Crate.get_fun fn_decl.id in
          let+ fn_sig =
            Poly.push_generics ~params:fundef.generics ~args:fn_decl.generics
            @@ fun _ -> Poly.subst_fn_sig fundef.signature
          in
          let fn_sig =
            if fundef.signature.is_variadic then
              let inputs = fn_sig.inputs in
              let extras = List.drop (List.length inputs) in_tys in
              { fn_sig with inputs = inputs @ extras }
            else fn_sig
          in
          [%l.info
            "Resolved function call to %a" Crate.pp_name fundef.item_meta.name];
          (exec_fun fn, Some fundef.item_meta.name, fn_sig)
    in
    function
    (* For static calls we don't need to check types, that's what the type
       checker does. *)
    | FnOpRegular fn_ptr ->
        let* fn = resolve_fn_ptr fn_ptr in
        perform_call fn
    (* Here we need to check the type of the actual function, as it could have
       been cast. *)
    | FnOpDynamic (op, _) ->
        let* fn_ptr = eval_operand op in
        let fn_ptr = Typed.cast_ptr_f fn_ptr in
        let* fn = State.lookup_fn fn_ptr in
        let* () =
          match fn with Real fn -> validate_call fn | Synthetic _ -> ok ()
        in
        perform_call fn

  (** Resolves a global into a *pointer* to where that global is *)
  and resolve_global (glob : Types.global_decl_ref) : Typed.([> T.sptr_f ] t) t
      =
    let decl = Crate.get_global glob.id in
    let@ generics =
      Poly.push_generics ~params:decl.generics ~args:glob.generics
    in
    let glob : Types.global_decl_ref = { glob with generics } in
    let* v_opt = State.load_global glob in
    match v_opt with
    | Some v -> ok Typed.((v : T.sptr_f t :> [> T.sptr_f ] t))
    | None ->
        (* First we allocate the global and store it in the State *)
        let kind : Alloc_kind.t =
          match decl.global_kind with
          | Static _ -> Static glob
          | NamedConst | AnonConst | VTableGlobal -> Const glob
        in
        let@ () = with_alloc_kind ~kind in
        let* ty = Poly.subst_ty decl.ty in
        if Layout.is_dst ty then
          (* An unsized constant, e.g. a [str], evaluates to a pointer to its
             contents, with their metadata: that is the global's place *)
          let* v = resolve_constant decl.value in
          let ptr = Typed.cast_ptr_f v in
          let+ () = State.store_global glob ptr in
          Typed.((ptr : T.sptr_f t :> [> T.sptr_f ] t))
        else
          let span = decl.item_meta.span.data in
          let* ptr =
            match decl.align.chosen with
            (* The allocation may be more aligned than its type, e.g. for a
               constant [&str] given as raw bytes *)
            | Some (SizeExprConstant { kind = CInteger align; _ }) ->
                let* layout = Layout.layout_of ty in
                State.alloc_untyped ~span ~zeroed:false ~size:layout.size
                  ~align:(BV.usizenz (z_of_scalar align))
                  ()
            | _ -> State.alloc_ty ~span ty
          in
          let* () = State.store_global glob ptr in
          (* And only after we compute it; this enables recursive globals *)
          let* v = resolve_constant decl.value in
          let+ () = State.store ptr ty v in
          [%l.info
            "Initialized global %a at %a to %a" Crate.pp_name
              decl.item_meta.name Typed.ppa ptr Typed.ppa v];
          Typed.((ptr : T.sptr_f t :> [> T.sptr_f ] t))

  and eval_operand (op : Expressions.operand) =
    match op with
    | Constant c -> resolve_constant c
    | Move place | Copy (place, _) | Read place ->
        (* I don't think the operand being [Move] matters at all, aside from
           function calls. See:
           https://github.com/rust-lang/unsafe-code-guidelines/issues/416 *)
        let* layout = Layout.layout_of place.ty in
        let* () = assert_not layout.uninhabited (`RefToUninhabited place.ty) in
        let* loc = resolve_place_lazy place in
        load_lazy loc place.ty

  and eval_operand_list = map_list ~f:eval_operand

  and eval_assert_msg (kind : GAst.builtin_assert_kind) : Error.assert_msg t =
    let eval_int op =
      eval_operand op
      |> map @@ Typed.cast_lit (TypesUtils.ty_as_scalar (type_of_operand op))
    in
    match kind with
    | BoundsCheck (len, index) ->
        let* len = eval_int len in
        let+ index = eval_int index in
        Error.BoundsCheck { len; index }
    | Overflow (op, l, r) ->
        let* l = eval_int l in
        let+ r = eval_int r in
        Error.Overflow (op, l, r)
    | OverflowNeg v ->
        let+ v = eval_int v in
        Error.OverflowNeg v
    | DivisionByZero v ->
        let+ v = eval_int v in
        Error.DivisionByZero v
    | RemainderByZero v ->
        let+ v = eval_int v in
        Error.RemainderByZero v
    | MisalignedPointerDereference (required, found) ->
        let* required = eval_int required in
        let+ found = eval_int found in
        Error.MisalignedPointerDereference { required; found }
    | NullPointerDereference -> ok Error.NullPointerDereference
    | NullReferenceCreated -> ok Error.NullReferenceCreated
    | InvalidEnumConstruction v ->
        let+ v = eval_int v in
        Error.InvalidEnumConstruction v
    | ResumedAfterReturn -> ok Error.ResumedAfterReturn
    | ResumedAfterPanic -> ok Error.ResumedAfterPanic
    | ResumedAfterDrop -> ok Error.ResumedAfterDrop

  and eval_rvalue (expr : Expressions.rvalue) expr_ty =
    match expr with
    | Use (op, _) -> eval_operand op
    (* Reference *)
    | RvRef (place, _borrow, _metadata) ->
        let* ptr = resolve_place place in
        let* () = Sptr.check_aligned ptr place.ty in
        let* () = Sptr.check_non_dangling ptr place.ty in
        let* () = State.fake_read ptr place.ty in
        State.borrow ptr expr_ty
    (* Raw pointer *)
    | RawPtr (place, _kind, _metadata) ->
        let+ p = resolve_place place in
        Typed.as_any p
    | UnaryOp (op, e) -> (
        let* v = eval_operand e in
        let ty = type_of_operand e in
        match op with
        | Not -> (
            let ty = TypesUtils.ty_as_scalar ty in
            let v = Typed.cast_lit ty v in
            match ty with
            | TBool -> ok (BV.not_bool v)
            | TInteger _ -> ok (BV.not v)
            | _ -> L.failwith "Invalid type for Not")
        | Neg _ -> (
            match type_of_operand e with
            | TScalar (TInteger _ as ty) ->
                let v = Typed.cast_lit ty v in
                let res, overflowed = ~-?v in
                let+ () = assert_not overflowed `Overflow in
                res
            | TScalar (TFloat fty) ->
                let v = Typed.cast_f fty v in
                ok (Typed.Float.neg v)
            | _ -> L.failwith "Invalid type for Neg")
        | Cast kind -> eval_cast ~from_ty:ty kind v
        | VTableLookup (vt_ref, field) ->
            (* reads the field of the vtable struct the metadata points to *)
            let* vt_ref = Poly.subst_tyref vt_ref in
            let vt = Typed.Ptr.ptr_of (Typed.cast_ptr_f v) in
            let idx = Crate.vtable_field_index vt_ref field in
            let* layout = Layout.layout_of (TAdt vt_ref) in
            let off = Layout.Fields_shape.offset_of idx layout.fields in
            let* ptr = Sptr.offset ~check_signed:true off vt in
            let field_ty = List.nth (Crate.as_struct_tys vt_ref) idx in
            State.load (Typed.Ptr.of_ptr_t ptr) field_ty)
    | BinaryOp (op, e1, e2) -> (
        let* v1 = eval_operand e1 in
        let* v2 = eval_operand e2 in
        match (type_of_operand e1, type_of_operand e2) with
        | ( TScalar ((TInteger _ | TChar | TBool) as ty),
            TScalar ((TInteger _ | TChar | TBool) as ty_r) ) -> (
            let v1 = Typed.cast_lit ty v1 in
            let v2 = Typed.cast_lit ty_r v2 in
            match op with
            | Ge | Gt | Lt | Le ->
                let signed = Layout.is_signed ty in
                let op =
                  match op with
                  | Ge -> BV.geq
                  | Gt -> BV.gt
                  | Lt -> BV.lt
                  | Le -> BV.leq
                  | _ -> assert false
                in
                ok (op ~signed v1 v2 |> BV.of_bool)
            | Eq -> ok (BV.of_bool (v1 ==@ v2))
            | Ne -> ok (BV.of_bool (Typed.not (v1 ==@ v2)))
            | Add _ | Sub _ | Mul _ | Div _ | Rem _ | Shl _ | Shr _ ->
                Core.eval_lit_binop op ty v1 v2
            | Cmp -> Core.cmp ~signed:(Layout.is_signed ty) v1 v2
            | BitOr | BitAnd | BitXor -> (
                let ty = TypesUtils.ty_as_scalar (type_of_operand e1) in
                let v1 = Typed.cast_lit ty v1 in
                let v2 = Typed.cast_lit ty v2 in
                match op with
                | BitOr -> ok (v1 |@ v2)
                | BitAnd -> ok (v1 &@ v2)
                | BitXor -> ok (v1 ^@ v2)
                | _ -> assert false))
        | ( ((TRawPtr _ | TRef _ | TFnPtr _) as ty_l),
            (TRawPtr _ | TRef _ | TFnPtr _) ) ->
            let p1 = Typed.cast_ptr_f v1 and p2 = Typed.cast_ptr_f v2 in
            let* pointee =
              match ty_l with
              | TRawPtr (pointee, _) | TRef (_, pointee, _) ->
                  Layout.normalise pointee
              | _ -> ok TypesUtils.mk_unit_ty
            in
            Core.eval_ptr_binop ~pointee op p1 p2
        | TScalar (TFloat fp), TScalar (TFloat _) -> (
            let v1 = Typed.cast_f fp v1 and v2 = Typed.cast_f fp v2 in
            match op with
            | Eq -> ok (BV.of_bool (v1 ==.@ v2))
            | Ne -> ok (BV.of_bool (Typed.not (v1 ==.@ v2)))
            | Ge -> ok (BV.of_bool (v1 >=.@ v2))
            | Gt -> ok (BV.of_bool (v1 >.@ v2))
            | Lt -> ok (BV.of_bool (v1 <.@ v2))
            | Le -> ok (BV.of_bool (v1 <=.@ v2))
            | Add _ -> ok (v1 +.@ v2)
            | Sub _ -> ok (v1 -.@ v2)
            | Mul _ -> ok (v1 *.@ v2)
            | Div _ -> ok (v1 /.@ v2)
            | Rem _ ->
                let+ r = Value_codec.optimised_rem v1 v2 in
                Typed.Float.fmod_of_rem r v1 v2
            | _ ->
                L.failwith "unexpected float binary operator (%a)"
                  Expressions.pp_binop op)
        | ty1, ty2 ->
            L.failwith "Invalid types for binary operator (%a %a %a): %a / %a"
              pp_ty ty1 Expressions.pp_binop op pp_ty ty2 Typed.ppa v1 Typed.ppa
              v2)
    | NullaryOp op -> (
        match op with
        | UbChecks ->
            (* See https://doc.rust-lang.org/std/intrinsics/fn.ub_checks.html
               Our execution already checks for UB, so we should return false,
               to indicate runtime UB checks aren't needed. *)
            ok (BV.of_bool Typed.v_false)
        | OverflowChecks ->
            (* See
               https://doc.rust-lang.org/nightly/std/intrinsics/fn.overflow_checks.html
               Our execution already checks for overflows, so we don't need them
               at runtime. *)
            ok (BV.of_bool Typed.v_false)
        | ContractChecks ->
            (* For now we don't do contracts. *)
            ok (BV.of_bool Typed.v_false))
    | Discriminant place -> resolve_discriminant place
    (* Enum aggregate *)
    | Aggregate (AggregatedAdt (adt, Some v_id, None), vals) ->
        let* adt = Poly.subst_tyref adt in
        let+ vals = eval_operand_list vals in
        Typed.Adt.mk_enum adt v_id vals
    (* Union aggregate *)
    | Aggregate (AggregatedAdt (adt, None, Some field), ops) ->
        let* adt = Poly.subst_tyref adt in
        let op =
          match ops with
          | [ op ] -> op
          | [] -> L.failwith "union aggregate with 0 values?"
          | _ :: _ -> L.failwith "union aggregate with >1 values?"
        in
        let* value = eval_operand op in
        let field = Types.FieldId.to_int field in
        let* layout = Layout.layout_of (TAdt adt) in
        let offset = Layout.Fields_shape.offset_of field layout.fields in
        let+ op_blocks =
          Value_codec.encode ~depth:0 ~offset value (type_of_operand op)
        in
        let op_blocks = Iter.to_list op_blocks in
        Typed.Adt.mk_union adt op_blocks
    (* Struct aggregate *)
    | Aggregate (AggregatedAdt (_, None, None), operands) ->
        let+ values = eval_operand_list operands in
        Typed.Adt.mk_tuple values
    (* Invalid aggregate (not sure, but seems like it) *)
    | Aggregate (AggregatedAdt (_, Some _, Some _), _) ->
        L.failwith "Invalid ADT aggregate kind"
    (* Array aggregate *)
    | Aggregate (AggregatedArray (ty, _size, _), operands) ->
        let* ty = Poly.subst_ty ty in
        let+ values = eval_operand_list operands in
        Typed.Adt.mk_array ty (Iarray.of_list values)
    (* Raw pointer construction *)
    | Aggregate (AggregatedRawPtr (_, _), operands) ->
        let* ptr, meta, meta_ty =
          match operands with
          | [ ptr_op; meta_op ] ->
              let* ptr = eval_operand ptr_op in
              let* meta = eval_operand meta_op in
              let+ meta_ty = Layout.normalise @@ type_of_operand meta_op in
              (ptr, meta, meta_ty)
          | _ -> L.failwith "Non-2 arguments in AggregatedRawPtr?"
        in
        let ptr = Typed.Ptr.ptr_of (Typed.cast_ptr_f ptr) in
        let+ meta =
          match meta_ty with
          | TAdt { builtin = Some TTuple; _ } when TypesUtils.ty_is_unit meta_ty
            ->
              ok None
          | TScalar (TInteger (Signed Isize | Unsigned Usize)) ->
              ok (Some (Typed.cast_i Usize meta))
          | TRawPtr _ | TRef _ ->
              ok (Some (Typed.Ptr.ptr_of (Typed.cast_ptr_f meta)))
          | TAdt adt when Crate.adt_has_lang_item RustcLangItemDynMetadata adt
            ->
              let nonnull, _marker =
                Typed.Adt.as_tuple2 (Typed.cast_tuple meta)
              in
              let vt = Typed.Adt.as_tuple1 (Typed.cast_tuple nonnull) in
              ok (Some (Typed.Ptr.ptr_of (Typed.cast_ptr_f vt)))
          | _ ->
              L.failwith "Unexpected meta type AggregatedRawPtr: %a" pp_ty
                meta_ty
        in
        Typed.Ptr.mk_ptr_f_opt ptr meta
    (* Array repetition *)
    | Repeat (value, len, _, _) ->
        let* ty = Poly.subst_ty (Layout.index_ty expr_ty) in
        let* value = eval_operand value in
        let* len = Poly.subst_constant_expr len in
        let len = z_of_constant_expr len in
        let+ len =
          of_opt_not_impl "array is too large to build" (Z.to_int_opt len)
        in
        (* FIXME: this is horrible for large arrays! *)
        let els = Iarray.init len (fun _ -> value) in
        Typed.Adt.mk_array ty els

  (** Casts [v], of type [from_ty], according to the given cast kind. *)
  and eval_cast ~(from_ty : Types.ty) (kind : Types.cast_kind) v =
    (* An integer of any type is cast to a pointer as a [usize] *)
    let as_usize () =
      let from_ty = TypesUtils.ty_as_scalar from_ty in
      Typed.cast_i Usize
      @@ Value_codec.cast_literal ~from_ty ~to_ty:(TInteger (Unsigned Usize))
      @@ Typed.cast_lit from_ty v
    in
    match kind with
    | CastPtrExposeProvenance to_ty ->
        let v = Typed.cast_ptr_f v in
        let v = Typed.Ptr.ptr_of v in
        let+ v' = Sptr.expose v in
        Value_codec.cast_literal ~from_ty:(TInteger (Unsigned Usize))
          ~to_ty:(TInteger to_ty) v'
    | CastPtrWithExposedProvenance (TPattern (TRawPtr _, NotNull)) ->
        let v = as_usize () in
        let* fptr = State.with_exposed v in
        if%sat Typed.Ptr.is_null @@ Typed.Ptr.ptr_of fptr then
          error (`UBTransmute "null pointer for !null pattern")
        else ok (Typed.as_any fptr)
    | CastPtrWithExposedProvenance _ ->
        let v = as_usize () in
        State.with_exposed v
    | CastRawPtr to_ty -> (
        match (from_ty, to_ty) with
        (* Charon lowers a constant pointer without provenance to a cast of its
           address *)
        | TScalar (TInteger _), TRawPtr _ ->
            ok (Typed.Ptr.of_address_f (as_usize ()))
        | _, (TRef (_, to_ty, _) | TRawPtr (to_ty, _)) ->
            let+ to_ty = Layout.normalise to_ty in
            if Layout.is_dst to_ty then v
            else
              let ptr = Typed.Ptr.ptr_of (Typed.cast_ptr_f v) in
              Typed.Ptr.of_ptr_t ptr
        | (TRef _ | TRawPtr _ | TFnPtr _), TFnPtr _ ->
            let ptr = Typed.Ptr.ptr_of (Typed.cast_ptr_f v) in
            ok (Typed.Ptr.of_ptr_t ptr)
        | _ ->
            L.failwith "unexpected types for CastRawPtr: %a -> %a" pp_ty from_ty
              pp_ty to_ty)
    | CastTransmute to_ | CastBoxDerefTransmute to_ ->
        State.transmute ~from:from_ty ~to_ v
    | CastScalar to_ty ->
        let from_ty = TypesUtils.ty_as_scalar from_ty in
        let v =
          match from_ty with
          | TFloat f -> (Typed.cast_f f v :> Typed.([ T.sint | T.sfloat ] t))
          | _ -> Typed.cast_lit from_ty v
        in
        ok (Value_codec.cast_literal ~from_ty ~to_ty v)
    | CastUnsize (_, MetaVTableUpcast [], _) -> ok v
    | CastUnsize (to_ty, meta, _) -> (
        let from_ty' = from_ty in
        let rec with_ptr_meta v = function
          | [] ->
              let prev = Typed.cast_ptr_f v in
              let help () =
                Fmt.str "don't know how to unsize %a -> %a" pp_ty from_ty' pp_ty
                  to_ty
              in
              let+ meta = resolve_unsizing_metadata ~help ~prev meta in
              Typed.Ptr.mk_ptr_f (Typed.Ptr.ptr_of prev) meta
          | idx :: rest ->
              let v = Typed.cast_tuple v in
              let+ target = with_ptr_meta (Typed.Adt.field_of idx v) rest in
              Typed.Adt.set_field idx target v
        in
        let* unsize_path = Layout.unsize_path ~from_ty:from_ty' ~to_ty in
        match unsize_path with
        | Some path -> with_ptr_meta v path
        | None -> not_impl "don't know how to unsize through %a" pp_ty from_ty)
    | CastConcretize (to_ty, _) -> (
        match to_ty with
        | TRef _ | TRawPtr _ ->
            let ptr = Typed.Ptr.ptr_of (Typed.cast_ptr_f v) in
            ok (Typed.Ptr.of_ptr_t ptr)
        | _ -> not_impl "don't know how to concretize to %a" pp_ty to_ty)
    | CastSubtype _ | CastFnPtrToUnsafe -> ok v
    | CastFnDefToFnPtr -> (
        match from_ty with
        | TFnDef fn_ptr ->
            (* Remove the binder of the function's regions, so that the
               variables of the caller are at the level [Poly] substitutes *)
            let fn_ptr =
              Substitute.(
                st_substitute_visitor#visit_fn_ptr
                  (subst_remove_binder_zero
                     { error_sb_subst with r_sb_subst = (fun _ -> RErased) })
                  fn_ptr.binder_value)
            in
            let* fn = resolve_fn_ptr fn_ptr in
            State.declare_fn fn
        | TFnPtr _ -> ok v
        | _ -> L.failwith "Invalid argument to CastFnPtr")

  (** The name of the panicking function called by [call], if it is known *)
  and panic_fn_name (call : GAst.call) =
    match call.func with
    | FnOpRegular { kind = Fun id; _ } ->
        Some (Fmt.to_to_string Crate.pp_name (Crate.get_fun id).item_meta.name)
    | _ -> None

  and exec_stmt (stmt : UllbcAst.statement) : unit t =
    [%l.info "Statement: %a" Crate.pp_statement stmt];
    let@ () = with_loc ~loc:stmt.span.data in
    match stmt.kind with
    | Nop -> ok ()
    | Assign (place, rval) ->
        let* loc = resolve_place_lazy place in
        let* v = eval_rvalue rval place.ty in
        store_lazy loc place.ty v
    | StorageLive local ->
        let* store = get_env () in
        let binding = Store.find local store in
        let* () =
          match binding.kind with
          | Stackptr ptr -> State.free ptr
          | Dead | Uninit | Value _ | Unowned _ -> ok ()
        in
        map_env (Store.declare_uninit local)
    | StorageDead local -> (
        let* store = get_env () in
        let binding = Store.find local store in
        match binding.kind with
        | Stackptr ptr ->
            let* () = State.free ptr in
            map_env (Store.dealloc local)
        | Uninit | Value _ | Unowned _ -> map_env (Store.dealloc local)
        | Dead -> ok ())
    | Assert ({ cond; expected; check_kind; call }, on_failure) ->
        let* cond = eval_operand cond in
        let cond = BV.to_bool @@ Typed.cast_lit TBool cond in
        let fail_cond = if expected then Typed.not cond else cond in
        if%sat fail_cond then
          let* err =
            match (on_failure, check_kind) with
            | AbortUndefinedBehavior, _ -> ok `UBAbort
            | AbortUnwindTerminate _, _ -> ok `UnwindTerminate
            | AbortPanic, Some kind ->
                let+ msg = eval_assert_msg kind in
                `PanicCheck msg
            | AbortPanic, None -> ok (`Panic (panic_fn_name call))
          in
          error err
        else ok ()
    | Borrowck (FakeRead _ | SetType _ | SetOutlives _) -> ok ()
    | PlaceMention place ->
        let+ _ = resolve_place place in
        ()
    | SetDiscriminant (place, variant) -> (
        let* layout = Layout.layout_of place.ty in
        let* variants =
          match layout.fields with
          | Enum (_, variants) -> ok variants
          | _ -> not_impl "setting the discriminant of a non-enum"
        in
        let* ptr = resolve_place place in
        let tagger, _ = variants.(Types.VariantId.to_int variant) in
        match tagger with
        | Some (offset, tag) ->
            let size = Typed.size_of_int tag / 8 in
            let tag_ty : Types.ty =
              TScalar (TInteger (Unsigned (uint_ty_of_size size)))
            in
            let ptr = Typed.Ptr.ptr_of ptr in
            let* ptr = Sptr.offset ~check_signed:true offset ptr in
            State.store (Typed.Ptr.of_ptr_t ptr) tag_ty tag
        | None ->
            (* The variant is untagged (or uninhabited), so it is only encoded
               by the value itself; it must thus already be that variant. *)
            let variants = Crate.as_enum (ty_as_adt place.ty) in
            let expected =
              (Types.VariantId.nth variants variant).discriminant
            in
            let* discr = State.load_discriminant ptr place.ty in
            assert_
              (discr ==@ BV.of_scalar expected)
              (`UBTransmute
                 "set discriminant of an enum to its untagged variant, but the \
                  value doesn't match"))

  and exec_block ~(body : UllbcAst.expr_body)
      ({ statements; terminator; _ } : UllbcAst.block) =
    let*^ () = Rustsymex.consume_fuel_steps 1 in
    let* () = iter_list statements ~f:exec_stmt in
    [%l.info "Terminator: %a" Crate.pp_terminator terminator];
    let@ () = with_loc ~loc:terminator.span.data in
    match terminator.kind with
    | Call ({ func; args; _ }, dest, target, on_unwind) ->
        let in_tys = List.map type_of_operand args in
        let* in_tys = Poly.subst_tys in_tys in
        let* out_ty = Poly.subst_ty dest.ty in
        let is_dyn_call = [%matches? FnOpDynamic _] func in
        let* exec_fun, name, fn_sig = resolve_function ~in_tys ~out_ty func in
        (* the expected types of the function may differ to those passed, e.g.
           with function pointers or dyn calls, so we transmute here. *)
        let* args =
          Iter.of_list_combine3 args in_tys fn_sig.inputs
          |> map_iter ~f:(fun (arg, from, to_) ->
              (* An unsized value is passed as a pointer to its data, that keeps
                 the metadata if the callee's parameter is unsized too; it is
                 thin if the callee is a vtable shim taking the receiver by
                 pointer, as for [<dyn FnOnce>::call_once]. *)
              let* from = Layout.normalise from in
              let* to_ = Layout.normalise to_ in
              if Layout.is_dst from then
                let place =
                  match (arg : Expressions.operand) with
                  | Move place | Copy (place, _) | Read place -> place
                  | Constant _ -> L.failwith "unsized constant argument"
                in
                let+ ptr = resolve_place place in
                if Layout.is_dst to_ then Typed.as_any ptr
                else Typed.Ptr.of_ptr_t (Typed.Ptr.ptr_of ptr)
              else
                let* arg = eval_operand arg in
                if (not is_dyn_call) || Types.equal_ty from to_ then ok arg
                else State.transmute ~from ~to_ arg)
        in
        [%l.info
          "Executing function with arguments [%a]"
            Fmt.(list ~sep:(any ", ") Typed.ppa)
            args];
        let fun_exec =
          with_extra_call_trace ?name ~loc:terminator.span.data
            ~msg:"Call trace"
          @@ with_env ~env:()
          @@ exec_fun args
        in
        unwind_with fun_exec
          ~f:(fun v ->
            [%l.info
              "Returned %a <- %a from %a" Crate.pp_place dest Typed.ppa v
                Crate.pp_fn_operand func];
            (* like with arguments, the callee's return type may differ from the
               one expected here. *)
            let* v =
              if (not is_dyn_call) || Types.equal_ty fn_sig.output out_ty then
                ok v
              else State.transmute ~from:fn_sig.output ~to_:out_ty v
            in
            let* loc = resolve_place_lazy dest in
            let* () = store_lazy loc out_ty v in
            let block = UllbcAst.BlockId.nth body.body target in
            exec_block ~body block)
          ~fe:(fun err ->
            let* () = State.add_error err in
            [%l.info "Unwinding from %a" Crate.pp_fn_operand func];
            let block = UllbcAst.BlockId.nth body.body on_unwind in
            exec_block ~body block)
    | Goto b ->
        let block = UllbcAst.BlockId.nth body.body b in
        exec_block ~body block
    | Return ->
        let ret_place = Charon_util.return_place body in
        let* loc = resolve_place_lazy ret_place in
        let* value = load_lazy loc ret_place.ty in
        Value_codec.ref_tys_in ret_place.ty value ~init:()
          ~f:(fun () ptr_ty ptr ->
            let pointee = get_pointee ptr_ty in
            let+ () = State.tb_load ptr pointee in
            (ptr, ()))
        |> map fst
    | Switch (switch, branches) ->
        let* discr =
          match switch.scrutinee with
          | SwitchValue op -> eval_operand op
          | SwitchDiscriminant p -> resolve_discriminant p
        in
        [%l.info
          "Switch %a: %a (else %a)" Typed.ppa discr
            Fmt.(
              list ~sep:comma
              @@ pair ~sep:(any "->") string UllbcAst.pp_block_id)
            (List.map
               (fun (v, b) ->
                 ( Fmt.to_to_string Crate.pp_constant_expr v,
                   GAst.BranchId.nth branches b ))
               switch.branches)
            Fmt.(option ~none:(any "UB") UllbcAst.pp_block_id)
            (Option.map (GAst.BranchId.nth branches) switch.fallback)];
        let rec aux = function
          | (c, br) :: rest ->
              let* c = resolve_constant c in
              if%sat Typed.not (c ==@ discr) then aux rest else ok br
          | [] -> (
              match switch.fallback with
              | Some br -> ok br
              | None -> not_impl "infallible match failed")
        in
        let* branch = aux switch.branches in
        let block = GAst.BranchId.nth branches branch in
        let block = UllbcAst.BlockId.nth body.body block in
        exec_block ~body block
    | Drop (drop_kind, place, fn_ptr, target, on_unwind) ->
        assert (drop_kind = Precise);
        let* place_ptr = resolve_place place in
        let* drop_fn = resolve_fn_ptr fn_ptr in
        let fun_exec =
          with_extra_call_trace ~loc:terminator.span.data ~msg:"Drop"
          @@ with_env ~env:()
          @@ exec_fun drop_fn [ (place_ptr :> Typed.(T.any t)) ]
        in
        unwind_with fun_exec
          ~f:(fun _ ->
            let block = UllbcAst.BlockId.nth body.body target in
            [%l.info "Dropped with %a" Fun_kind.pp drop_fn];
            exec_block ~body block)
          ~fe:(fun err ->
            let* () = State.add_error err in
            [%l.info "Unwinding drop from %a" Fun_kind.pp drop_fn];
            let block = UllbcAst.BlockId.nth body.body on_unwind in
            exec_block ~body block)
    | UndefinedBehavior -> error `UBAbort
    | UnwindTerminate _ -> error `UnwindTerminate
    | Panic (call, _) -> error (`Panic (panic_fn_name call))
    | UnwindResume -> State.pop_error ()
    | TAssert ({ cond; expected; check_kind; _ }, target, on_unwind) ->
        let* cond = eval_operand cond in
        let cond = BV.to_bool @@ Typed.cast_lit TBool cond in
        let fail_cond = if expected then Typed.not cond else cond in
        if%sat fail_cond then (
          let* err =
            match check_kind with
            | Some kind ->
                let+ msg = eval_assert_msg kind in
                `PanicCheck msg
            | None -> ok (`Panic None)
          in
          let* trace = get_trace () in
          Error.log_at trace err;
          let* () = State.add_error (Error.decorate trace err) in
          [%l.info "Unwinding from failed assert"];
          let block = UllbcAst.BlockId.nth body.body on_unwind in
          exec_block ~body block)
        else
          let block = UllbcAst.BlockId.nth body.body target in
          exec_block ~body block
    | InlineAsm _ -> not_impl "inline assembly is not supported"
    | DropEmptyBox _ -> not_impl "DropEmptyBox terminator"

  and exec_real_fun (fundef : UllbcAst.fun_decl) (generics : Types.generic_args)
      args =
    let name = fundef.item_meta.name in
    let name_str = Fmt.to_to_string Crate.pp_name name in
    let@ () = StateM.with_frame name_str in
    let@ generics = Poly.push_generics ~params:fundef.generics ~args:generics in
    let () = Soteria.Stats.As_ctx.incr StatKeys.function_calls in
    match fundef.body with
    | IntrinsicBody (name, _arg_names, _, _) ->
        Std_funs.eval_intrinsic fundef name generics exec_fun args
    | ExternBody (name, _) -> Std_funs.eval_extern fundef name exec_fun args
    | UnstructuredBody body -> (
        match Std_funs.eval_stub fundef exec_fun generics with
        | Some stub -> stub args
        | None when fundef.signature.is_variadic ->
            not_impl ~issue:479
              "can't execute the body of the C-variadic function %s" name_str
        | None ->
            let@ () = with_loc ~loc:fundef.item_meta.span.data in
            let@@ () = with_env ~env:Store.empty in
            let* protected = alloc_stack body.locals args in
            let starting_block = List.hd body.body in
            let exec_block = exec_block ~body starting_block in
            unwind_with exec_block
              ~f:(fun value ->
                (* HACK: this is.. really bad. We need proper deallocation of
                   locals, and figure out why we need this in the first
                   place. *)
                let protected_address =
                  match fundef.signature.output with
                  | TRef (RStatic, _, _) | TRawPtr _ ->
                      Some (Typed.Ptr.ptr_of (Typed.cast_ptr_f value))
                  | _ -> None
                in
                let+ () = dealloc_stack ?protected_address protected in
                value)
              ~fe:(fun err ->
                let* () = dealloc_stack protected in
                error_raw err))
    | OpaqueBody | MissingBody | ErrorBody _ -> (
        match Std_funs.eval_stub fundef exec_fun generics with
        | Some stub -> stub args
        | None -> (
            match fundef.body with
            | OpaqueBody ->
                not_impl "can't execute function %a, compilation skipped it"
                  Crate.pp_name name
            | MissingBody ->
                if (Config.get ()).sysroot <> Some "default" then
                  not_impl
                    "can't execute function %a, the function's body was not \
                     found while compiling"
                    Crate.pp_name name
                else
                  let cmd =
                    Fmt.str "cargo +%s miri setup --print-sysroot"
                      (Lazy.force Frontend_runtime.Cmd.toolchain_version)
                  in
                  let tip =
                    ( "either do not pass `--sysroot default`, or to get a \
                       sysroot manually, run",
                      Some cmd )
                  in
                  (not_impl ~tip ~issue:322)
                    "can't execute function %a, try not passing `--sysroot \
                     default`"
                    Crate.pp_name name
            | ErrorBody err ->
                not_impl
                  "can't execute function %a, the frontend does not support \
                   compiling it (%s)"
                  Crate.pp_name name err.msg
            | _ -> L.failwith "impossible"))
    | TargetDispatchBody _ -> L.failwith "Target dispatch not supported"
    | StructuredBody _ -> L.failwith "Impossibe: encountered LLBC?"

  and exec_fun (fn : Fun_kind.t) args =
    match fn with
    | Synthetic GenericDropInPlace -> ok Typed.Adt.unit
    | Synthetic (DropOpaque id) ->
        let ptr =
          match args with
          | [ ptr ] -> Typed.cast_ptr_f ptr
          | _ -> L.failwith "drop of an opaque value expects one argument"
        in
        let* v = State.load ptr (TVar (Free id)) in
        let+ () = State.drop_opaque id v in
        Typed.Adt.unit
    | Real fundef ->
        let fn = Crate.get_fun fundef.id in
        exec_real_fun fn fundef.generics args

  (** Used in RUXt that needs to hijack drop glues. *)
  let exec_fn_ptr_compo ~args ~state (fn_ptr : Types.fn_ptr) =
    let@ () = run ~env:Store.empty ~state in
    let* fn = resolve_fn_ptr fn_ptr in
    with_env ~env:() @@ exec_fun fn args

  (** Runs [fundef] as an entry point, with its generic parameters free, or else
      instantiated with [generics] *)
  let exec_fun ?generics ~args (fundef : UllbcAst.fun_decl) =
    (* HACK: we protect this function with a bind to make sure no effects are
       raised before the handlers are correctly setup. For a way of fixing this,
       see
       https://github.com/soteria-tools/soteria/commit/23bdf7aecf6e80752f98129865ce6d5892d41a2f *)
    let* () = ok () in
    let@@ () =
      with_extra_call_trace ~name:fundef.item_meta.name
        ~loc:fundef.item_meta.span.data ~msg:"Entry point"
    in
    let@ () = StateM.with_frame "Entry point" in
    let* () =
      if List.compare_lengths fundef.signature.inputs args = 0 then ok ()
      else
        let expected = List.length fundef.signature.inputs in
        let received = List.length args in
        error (`InvalidFnArgCount (expected, received))
    in
    let generics = Option.value generics ~default:(entry_generics fundef) in
    exec_real_fun fundef generics args

  let exec_fun_compo ?generics ~args ~state (fundef : UllbcAst.fun_decl) =
    let@ () = run ~env:() ~state in
    exec_fun ?generics ~args fundef

  let exec_fun_as_whole_prog ~args ~state (fundef : UllbcAst.fun_decl) =
    Rustsymex.map (fun (res, state) ->
        Compo_res.map (fun v -> (v, state))
        @@ Compo_res.map_error (fun e -> (e, state)) res)
    @@
    let@ () = run ~env:() ~state in
    let* value = exec_fun ~args fundef in
    let value = Typed.Expr.of_value value in
    let* () = State.run_thread_exits () in
    if (Config.get ()).ignore_leaks then ok value
    else
      let@ () = with_loc ~loc:fundef.item_meta.span.data in
      let+ () = State.leak_check () in
      value
end
