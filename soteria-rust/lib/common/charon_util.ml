open Charon

let size_of_int_ty : Values.int_ty -> int = function
  | I128 -> 16
  | I64 -> 8
  | I32 -> 4
  | I16 -> 2
  | I8 -> 1
  | Isize -> Crate.pointer_size ()

let size_of_uint_ty : Values.u_int_ty -> int = function
  | U128 -> 16
  | U64 -> 8
  | U32 -> 4
  | U16 -> 2
  | U8 -> 1
  | Usize -> Crate.pointer_size ()

let uint_ty_of_size : int -> Values.u_int_ty = function
  | 16 -> U128
  | 8 -> U64
  | 4 -> U32
  | 2 -> U16
  | 1 -> U8
  | size -> L.failwith "uint_ty_of_size: no unsigned type of size %d" size

let size_of_literal_ty : Types.scalar_type -> int = function
  | TInteger (Signed int_ty) -> size_of_int_ty int_ty
  | TInteger (Unsigned uint_ty) -> size_of_uint_ty uint_ty
  | TBool -> 1
  | TChar -> 4
  | TFloat F16 -> 2
  | TFloat F32 -> 4
  | TFloat F64 -> 8
  | TFloat F128 -> 16

let[@inline] is_signed : Types.scalar_type -> bool =
  [%matches? TInteger (Signed _)]

let z_of_scalar : Values.integer_value -> Z.t = function
  | SignedInteger (ty, v) when Z.lt v Z.zero ->
      let bits = size_of_int_ty ty * 8 in
      Z.(v land pred (one lsl bits))
  | UnsignedInteger (_, v) | SignedInteger (_, v) -> v

let type_of_operand : Expressions.operand -> Types.ty = function
  | Constant c -> c.ty
  | Copy (p, _) | Read p | Move p -> p.ty

let lit_to_string = Print.scalar_type_to_string

let ty_as_float : Types.ty -> Values.float_type = function
  | TScalar (TFloat f) -> f
  | _ -> L.failwith "ty_as_float: not a float type"

let pp_literal_ty = Fmt.of_to_string Print.scalar_type_to_string

let lit_of_int_ty : Types.integer_type -> Types.scalar_type =
 fun ity -> TInteger ity

let lit_of_scalar : Values.integer_value -> Types.scalar_type = function
  | SignedInteger (ity, _) -> TInteger (Signed ity)
  | UnsignedInteger (uty, _) -> TInteger (Unsigned uty)

let int_ty_of_lit_ty : Types.scalar_type -> Types.integer_type = function
  | TInteger ity -> ity
  | _ -> L.failwith "int_ty_of_lit_ty: not an int literal"

let z_of_constant_expr : Types.constant_expr -> Z.t = function
  | { kind = CInteger s; _ } -> z_of_scalar s
  | cg ->
      L.failwith "int_of_const_generic: unhandled const: %a"
        Types.pp_constant_expr cg

let rec pp_ty fmt : Types.ty -> unit = function
  | TAdt { id; generics; builtin = None | Some TBox } ->
      let adt = Crate.get_adt_raw id in
      let name, generics =
        match List.rev adt.item_meta.name with
        | PeInstantiated generics :: rest ->
            (List.rev rest, generics.binder_value)
        | _ ->
            let args =
              if (Config.get ()).polymorphic then generics
              else TypesUtils.empty_generic_args
            in
            (adt.item_meta.name, args)
      in
      Fmt.pf fmt "%a%a" Crate.pp_name name Crate.pp_generic_args generics
  | TAdt ({ builtin = Some TTuple; _ } as tref) ->
      Fmt.pf fmt "(%a)"
        (Fmt.list ~sep:(Fmt.any ", ") pp_ty)
        (Crate.as_struct_tys tref)
  | TArray (ty, { kind = CInteger len; _ }, _) ->
      Fmt.pf fmt "[%a; %a]" pp_ty ty Z.pp_print (z_of_scalar len)
  | TArray (ty, _, _) -> Fmt.pf fmt "[%a; ?]" pp_ty ty
  | TSlice (ty, _) -> Fmt.pf fmt "[%a]" pp_ty ty
  | TAdt { builtin = Some TStr; _ } -> Fmt.string fmt "str"
  | TScalar lit -> pp_literal_ty fmt lit
  | TNever -> Fmt.string fmt "!"
  | TRef (_, ty, RMut) -> Fmt.pf fmt "&mut %a" pp_ty ty
  | TRef (_, ty, RShared) -> Fmt.pf fmt "&%a" pp_ty ty
  | TRawPtr (ty, RMut) -> Fmt.pf fmt "*mut %a" pp_ty ty
  | TRawPtr (ty, RShared) -> Fmt.pf fmt "*const %a" pp_ty ty
  | TFnPtr { binder_value = { inputs; output; is_unsafe; _ }; _ } ->
      Fmt.pf fmt "%sfn (%a) -> %a"
        (if is_unsafe then "unsafe " else "")
        Fmt.(list ~sep:(any ", ") pp_ty)
        inputs pp_ty output
  | TDynTrait _ -> Fmt.string fmt "dyn <trait>"
  | TTraitType (tref, type_id, _) ->
      Fmt.pf fmt "Trait<%a>::%s" Crate.pp_trait_ref tref
        (Crate.get_assoc_type_name tref type_id)
  | TFnDef { binder_value = { kind = Fun fid; _ }; _ } ->
      let f = Crate.get_fun fid in
      Fmt.pf fmt "fn %a" Crate.pp_name f.item_meta.name
  | TPtrMetadata ty -> Fmt.pf fmt "meta(%a)" pp_ty ty
  | TFnDef _ -> Fmt.string fmt "fn ?"
  | TVar var -> Fmt.string fmt (Print.type_db_var_to_pretty_string var)
  | TError err -> Fmt.pf fmt "Error(%s)" err
  | TPattern (ty, pat) -> Fmt.pf fmt "%a is %a" pp_ty ty pp_type_pattern pat

and pp_type_pattern fmt : Types.type_pattern -> unit = function
  | Range (start_expr, stop_expr) ->
      Fmt.pf fmt "%a..=%a" Z.pp_print
        (z_of_constant_expr start_expr)
        Z.pp_print
        (z_of_constant_expr stop_expr)
  | OrPattern pats ->
      Fmt.pf fmt "(%a)" (Fmt.list ~sep:(Fmt.any " | ") pp_type_pattern) pats
  | NotNull -> Fmt.string fmt "!null"

let field_tys = List.map (fun (f : Types.field) -> f.field_ty)

let empty_span_data : Meta.span_data =
  {
    beg_loc = { line = 0; col = 0 };
    end_loc = { line = 0; col = 0 };
    file = { name = Virtual ""; contents = None; crate_name = "" };
  }

let empty_span : Meta.span =
  { data = empty_span_data; generated_from_span = None }

let fields_of_tys : Types.ty list -> Types.field list =
  List.mapi (fun i field_ty : Types.field ->
      {
        span = empty_span;
        attr_info =
          {
            attributes = [];
            inline = None;
            rename = None;
            public = true;
            exported = true;
          };
        field_name = "_" ^ string_of_int i;
        is_positional = true;
        field_ty;
      })

let mk_array_ty ty len : Types.ty =
  TArray
    ( ty,
      {
        ty = TypesUtils.mk_usize_ty;
        kind = CInteger (UnsignedInteger (Usize, len));
      },
      None )

(** The type [*const ()] *)
let unit_ptr = Types.TRawPtr (TypesUtils.mk_unit_ty, RShared)

(** The type [&()] *)
let unit_ref = Types.TRef (RErased, TypesUtils.mk_unit_ty, RShared)

(** The type [u8] *)
let u8_ty = Types.TScalar (TInteger (Unsigned U8))

let mk_sig ?(is_unsafe = false) ?(is_variadic = false)
    ?(abi = Types.RustcExternAbiRust) inputs output : Types.fun_sig =
  { inputs; output; is_unsafe; is_variadic; abi }

let decl_has_attr (decl : GAst.fun_decl) attr =
  List.exists
    (function Meta.AttrUnknown { path; _ } -> path = attr | _ -> false)
    decl.item_meta.attr_info.attributes

let meta_get_attr (meta : Types.item_meta) attr =
  List.find_map
    (function
      | Meta.AttrUnknown { path; args } when path = attr -> args | _ -> None)
    meta.attr_info.attributes

let decl_get_attr (decl : GAst.fun_decl) attr =
  meta_get_attr decl.item_meta attr

let adt_is_lang_item lang_item (adt : Types.type_decl_ref) =
  let adt = Crate.get_adt_raw adt.id in
  Option.is_some_and
    (Types.equal_rustc_lang_item lang_item)
    adt.item_meta.lang_item

let adt_is_box = adt_is_lang_item RustcLangItemOwnedBox
let adt_is_unsafe_cell = adt_is_lang_item RustcLangItemUnsafeCell

let rec get_pointee : Types.ty -> Types.ty = function
  | TRef (_, ty, _)
  | TRawPtr (ty, _)
  | TAdt { generics = { types = [ ty ]; _ }; builtin = Some TBox; _ } ->
      ty
  | TPattern (ty, _) -> get_pointee ty
  | TAdt ({ builtin = Some TBox; _ } as adt) -> (
      if (Config.get ()).polymorphic then List.hd adt.generics.types
      else
        let adt = Crate.get_adt adt in
        match List.last adt.item_meta.name with
        | PeInstantiated gargs -> List.hd gargs.binder_value.types
        | _ -> L.failwith "Box with non instantiates args in monomorphic mode?")
  | _ -> L.failwith "Non-pointer type given to get_pointee"

let ty_as_adt : Types.ty -> Types.type_decl_ref = function
  | TAdt tref -> tref
  | _ -> invalid_arg "ty_as_adt: not an ADT type"

let ty_as_adt_opt : Types.ty -> Types.type_decl_ref option = function
  | TAdt tref -> Some tref
  | _ -> None

let return_place (body : 'a GAst.gexpr_body) : Expressions.place =
  let ret_id = Expressions.LocalId.zero in
  let local = Expressions.LocalId.nth body.locals.locals ret_id in
  { kind = PlaceLocal ret_id; ty = local.local_ty }

(** Whether the given type is monomorphic, i.e. contains no type variables.
    {b This is a conservative estimate}: [struct Foo<T> {}] is considered
    polymorphic despite the generics being unused. *)
let ty_is_monomorphic ty =
  let exception FoundGeneric in
  let ty_visitor =
    object (_)
      inherit [_] Types.iter_ty
      method! visit_TVar _ _ = raise_notrace FoundGeneric
    end
  in
  try
    ty_visitor#visit_ty () ty;
    true
  with FoundGeneric -> false

(** Whether the given type decl ref is properly substituted, i.e. it contains no
    bound type variables. This can still return [true] for polymorphic type decl
    refs, e.g. [Option<@Free0>], but we guarantee all type variables are free.
*)
let tyref_is_substituted ty =
  let exception FoundBoundVar in
  let ty_visitor =
    object (_)
      inherit [_] Types.iter_ty

      method! visit_TVar _ =
        function Free _ -> () | Bound _ -> raise_notrace FoundBoundVar
    end
  in
  try
    ty_visitor#visit_type_decl_ref () ty;
    true
  with FoundBoundVar -> false

let pp_span_data_ ~unstable_range ft
    ({ file; beg_loc; end_loc } : Meta.span_data) =
  let clean_filename name =
    let parts = String.split_on_char '/' name in
    if List.compare_length_with parts 3 <= 0 then name
    else
      let last_3 = List.rev (List.take 3 (List.rev parts)) in
      ".../" ^ String.concat "/" last_3
  in
  let pp_filename ft ({ name; _ } : Meta.file) =
    match name with
    | Local name -> Fmt.string ft (clean_filename name)
    | Virtual name -> Fmt.pf ft "%s (virtual)" (clean_filename name)
    | NotReal name -> Fmt.pf ft "%s (synthetic)" (clean_filename name)
  in
  let pp_range ft ((start, stop) : Meta.loc * Meta.loc) =
    if start.line = stop.line then
      Fmt.pf ft "%d:%d-%d" start.line start.col stop.col
    else Fmt.pf ft "%d:%d-%d:%d" start.line start.col stop.line stop.col
  in
  let pp_range =
    if unstable_range then
      Soteria.Logs.Printers.pp_unstable ~name:"range" pp_range
    else pp_range
  in
  Fmt.pf ft "%a:%a" pp_filename file pp_range (beg_loc, end_loc)

let pp_span_data = pp_span_data_ ~unstable_range:true

(** As [pp_span_data], but the range is printed even when unstable values are
    hidden *)
let pp_span_data_with_range = pp_span_data_ ~unstable_range:false

(** The generic arguments an entry point runs with: its generic parameters, as
    free variables *)
let entry_generics (fun_decl : UllbcAst.fun_decl) : Types.generic_args =
  TypesUtils.generic_args_of_params () fun_decl.generics

(** The signature of an entry point as it runs, instantiated with
    {!entry_generics} *)
let entry_signature (fun_decl : UllbcAst.fun_decl) : Types.fun_sig =
  let open Substitute in
  let subst =
    make_sb_subst_from_generics fun_decl.generics (entry_generics fun_decl) Self
  in
  st_substitute_visitor#visit_fun_sig
    (subst_at_binder_zero subst)
    fun_decl.signature
