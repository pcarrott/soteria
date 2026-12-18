module Charon = struct
  include Charon

  module Types = struct
    include Charon.Types

    let renaming (f : type_var_id -> type_var_id) =
      object
        inherit [_] map_ty

        method! visit_TVar _ =
          function Free id -> TVar (Free (f id)) | Bound _ as v -> TVar v
      end

    let map_ty f = (renaming f)#visit_ty ()

    (* Replaces the type variable [id] by the type [ty'] *)
    let substitution id (ty' : ty) =
      object
        inherit [_] map_ty

        method! visit_TVar _ =
          function
          | Free id' when TypeVarId.equal_id id id' -> ty'
          | v -> TVar v
      end

    let subst_ty id ty' = (substitution id ty')#visit_ty ()

    (* Whether [ty] is the type variable [id] *)
    let equal_tvar id = function
      | TVar (Free id') -> TypeVarId.equal_id id id'
      | _ -> false

    let iter_ty (ty : ty) f =
      let visitor =
        object
          inherit [_] iter_ty
          method! visit_TVar _ = function Free id -> f id | Bound _ -> ()
        end
      in
      visitor#visit_ty () ty

    let mentions id (ty : ty) =
      let exception Found in
      try
        iter_ty ty (fun id' -> if TypeVarId.equal_id id id' then raise Found);
        false
      with Found -> true

    (* Regions and trait references do not distinguish the values of a type *)
    let erase =
      let visitor =
        object (self)
          inherit [_] map_ty
          method! visit_region _ _ = RErased

          method! visit_generic_args env generics =
            {
              generics with
              regions = [];
              types = List.map (self#visit_ty env) generics.types;
              trait_refs = [];
            }
        end
      in
      visitor#visit_ty ()

    (* Numbers type variables from 0, in order of first occurrence. *)
    let numbering () : type_var_id -> type_var_id =
      let seen = ref [] in
      fun id ->
        match List.assoc_opt id !seen with
        | Some n -> n
        | None ->
            let n = TypeVarId.of_int (List.length !seen) in
            seen := (id, n) :: !seen;
            n

    (* The renaming of the type variables of [ty] into those of its canonical
       form. *)
    let to_canonical ty =
      let number = numbering () in
      iter_ty (erase ty) (fun id -> ignore (number id));
      number

    (* The type variable [id] moved out of the way of the type variables of the
       crate, and of those numbered from 0 in canonical forms *)
    let moved_out id = TypeVarId.of_int (0x10000 + TypeVarId.to_int id)

    (* The renaming of the type variables of the canonical form of [ty] back
       into those of [ty]. Other type variables are unrelated to those of [ty]:
       they are moved out of their way. *)
    let of_canonical ty =
      let number = numbering () in
      let bindings = ref [] in
      iter_ty (erase ty) (fun id -> bindings := (number id, id) :: !bindings);
      fun id ->
        match List.assoc_opt id !bindings with
        | Some id -> id
        | None -> moved_out id

    (* The canonical form of [ty] is unique up to a one-to-one renaming of type
       variables. *)
    let canonical ty = map_ty (to_canonical ty) (erase ty)

    (* The type variables of [pat] with the types that they stand for in [ty],
       in order of first occurrence, when [ty] is an instance of [pat] up to its
       lifetimes: each type variable stands for a single type *)
    let match_ty (pat : ty) (ty : ty) =
      let rec aux acc pat ty =
        match (pat, ty) with
        | TVar var, _ -> (
            match List.assoc_opt var acc with
            | None -> Some ((var, ty) :: acc)
            | Some ty' -> if equal_ty ty ty' then Some acc else None)
        | TAdt a, TAdt b
          when a.id = b.id
               && a.builtin = b.builtin
               && a.generics.const_generics = b.generics.const_generics ->
            all acc a.generics.types b.generics.types
        | TRef (_, pat, k), TRef (_, ty, k') when k = k' -> aux acc pat ty
        | _ -> if equal_ty pat ty then Some acc else None
      and all acc pats tys =
        if List.compare_lengths pats tys <> 0 then None
        else
          ListLabels.fold_left2 pats tys ~init:(Some acc) ~f:(fun acc pat ty ->
              Option.bind acc (fun acc -> aux acc pat ty))
      in
      Option.map List.rev (aux [] pat ty)

    (* Whether [ty] is an ADT that is not built into Charon *)
    let is_custom_adt = function
      | TAdt { builtin = None; _ } -> true
      | _ -> false

    (* The types of the components of a tuple, or of the contents of a box *)
    let components : ty -> ty list option = function
      | TAdt { builtin = Some TTuple; generics = { types; _ }; _ } -> Some types
      | TAdt { builtin = Some TBox; generics = { types = pointee :: _; _ }; _ }
        ->
          Some [ pointee ]
      | _ -> None

    (* The type [ty] followed by the types of its parts, from left to right:
       tuples and boxes are made of their components, and references of their
       pointees *)
    let rec parts ty =
      ty
      ::
      (match (components ty, ty) with
      | Some tys, _ -> List.concat_map parts tys
      | None, TRef (_, pointee, _) -> parts pointee
      | None, _ -> [])

    (* The types of the values that a value of type [ty] is built from, from
       left to right: the parts of [ty] that have no parts of their own *)
    let leaves ty =
      List.filter
        (fun ty ->
          match (components ty, ty) with
          | None, TRef _ | Some _, _ -> false
          | _ -> true)
        (parts ty)
  end

  module TraitImpl = struct
    (* For each region and type argument of the type that an impl is for,
       whether it is a parameter that the impl marks [#[may_dangle]]. The impl
       may list its parameters in another order than the arguments. *)
    type dangling = bool list * bool list

    let may_dangle (impl : GAst.trait_impl) : dangling =
      let region (r : Types.region) =
        match r with
        | RVar (Bound (0, id)) ->
            List.exists
              (fun (p : Types.region_param) -> p.index = id && p.may_dangle)
              impl.generics.regions
        | _ -> false
      in
      let ty (ty : Types.ty) =
        match ty with
        | TVar (Bound (0, id)) ->
            List.exists
              (fun (p : Types.type_param) -> p.index = id && p.may_dangle)
              impl.generics.types
        | _ -> false
      in
      match impl.impl_trait.generics.types with
      | TAdt { generics; _ } :: _ ->
          (List.map region generics.regions, List.map ty generics.types)
      | _ -> ([], [])

    (* Splits the arguments [generics] of the type that an impl is for into the
       regions and the types that the impl does not mark [#[may_dangle]], and
       the types that it marks *)
    let split_dangling ((regions, tys) : dangling)
        (generics : Types.generic_args) =
      let split marks l =
        List.mapi (fun i x -> (List.nth_opt marks i = Some true, x)) l
        |> List.partition_map (fun (marked, x) ->
            if marked then Either.Right x else Either.Left x)
      in
      let kept_regions, _ = split regions generics.regions in
      let kept_tys, marked_tys = split tys generics.types in
      (kept_regions, kept_tys, marked_tys)
  end

  (** Prints Charon items as Rust source, resolving their declarations in the
      crate of the environment *)
  module PrintRust = struct
    type env = {
      fmt_env : PrintFmt.fmt_env;
      in_crate : bool;
          (** Whether the items of the crate are referred to from within it,
              through [crate::], rather than through the crate's name *)
      ty_var_name : (Types.TypeVarId.id -> string) option;
          (** The names of the free type variables, if they are not those in
              [fmt_env] *)
    }

    let mk_env ?(in_crate = false) ?ty_var_name fmt_env =
      { fmt_env; in_crate; ty_var_name }

    let pp_string = Format.pp_print_string

    let int_ty_name : Values.int_ty -> string = function
      | Isize -> "isize"
      | I8 -> "i8"
      | I16 -> "i16"
      | I32 -> "i32"
      | I64 -> "i64"
      | I128 -> "i128"

    let u_int_ty_name : Values.u_int_ty -> string = function
      | Usize -> "usize"
      | U8 -> "u8"
      | U16 -> "u16"
      | U32 -> "u32"
      | U64 -> "u64"
      | U128 -> "u128"

    let float_ty_name : Types.float_type -> string = function
      | F16 -> "f16"
      | F32 -> "f32"
      | F64 -> "f64"
      | F128 -> "f128"

    let scalar_name : Types.scalar_type -> string = function
      | TInteger (Signed ty) -> int_ty_name ty
      | TInteger (Unsigned ty) -> u_int_ty_name ty
      | TFloat ty -> float_ty_name ty
      | TBool -> "bool"
      | TChar -> "char"

    (* An item of another crate is named by its visible path, through public
       re-exports, as the path of its definition may go through private
       modules *)
    let pp_path (env : env) (fmt : Format.formatter)
        ({ name; is_local; visible_path; _ } : Types.item_meta) : unit =
      let pp_elem fmt : Types.path_elem -> unit = function
        | PeIdent (ident, _) -> pp_string fmt ident
        | elem -> PrintFmt.pp_path_elem env.fmt_env fmt elem
      in
      match (name, visible_path) with
      | PeIdent _ :: name, _ when is_local && env.in_crate ->
          Format.fprintf fmt "crate::%a"
            (PrintFmt.pp_sep_list "::" pp_elem)
            name
      | _, Some path when not is_local -> pp_string fmt path
      | name, _ -> PrintFmt.pp_sep_list "::" pp_elem fmt name

    let rec pp_ty (env : env) (fmt : Format.formatter) (ty : Types.ty) : unit =
      match ty with
      | TScalar ty -> pp_string fmt (scalar_name ty)
      | TAdt { builtin = Some TTuple; generics = { types; _ }; _ } ->
          let comma = if List.length types = 1 then "," else "" in
          Format.fprintf fmt "(%a%s)"
            (PrintFmt.pp_sep_list ", " (pp_ty env))
            types comma
      | TAdt { builtin = Some TStr; _ } -> pp_string fmt "str"
      | TAdt adt -> pp_adt env ~turbofish:false fmt adt
      | TRef (_, ty, RShared) -> Format.fprintf fmt "&%a" (pp_ty env) ty
      | TRef (_, ty, RMut) -> Format.fprintf fmt "&mut %a" (pp_ty env) ty
      | TRawPtr (ty, RShared) -> Format.fprintf fmt "*const %a" (pp_ty env) ty
      | TRawPtr (ty, RMut) -> Format.fprintf fmt "*mut %a" (pp_ty env) ty
      | TArray (ty, len, _) ->
          Format.fprintf fmt "[%a; %a]" (pp_ty env) ty
            (PrintFmt.pp_constant_expr env.fmt_env)
            len
      | TSlice (ty, _) -> Format.fprintf fmt "[%a]" (pp_ty env) ty
      | TVar (Free id) when Option.is_some env.ty_var_name ->
          pp_string fmt (Option.get env.ty_var_name id)
      (* The remaining types are printed in Charon's syntax *)
      | _ -> PrintFmt.pp_ty env.fmt_env fmt ty

    and pp_adt (env : env) ~(turbofish : bool) (fmt : Format.formatter)
        ({ id; generics; builtin } : Types.type_decl_ref) : unit =
      let { item_meta; _ } : Types.type_decl =
        Types.TypeDeclId.Map.find id env.fmt_env.crate.type_decls
      in
      (match builtin with
      | Some TBox -> pp_string fmt "Box"
      | _ -> pp_path env fmt item_meta);
      pp_generics env ~turbofish fmt generics

    and pp_generics (env : env) ~(turbofish : bool) (fmt : Format.formatter)
        ({ types; const_generics; _ } : Types.generic_args) : unit =
      let pp_arg fmt = function
        | `Ty ty -> pp_ty env fmt ty
        | `Const c -> PrintFmt.pp_constant_expr env.fmt_env fmt c
      in
      match
        List.map (fun ty -> `Ty ty) types
        @ List.map (fun c -> `Const c) const_generics
      with
      | [] -> ()
      | args ->
          let turbofish = if turbofish then "::" else "" in
          Format.fprintf fmt "%s<%a>" turbofish
            (PrintFmt.pp_sep_list ", " pp_arg)
            args

    let pp_impl (env : env) (fmt : Format.formatter) : Types.impl_elem -> unit =
      function
      | ImplElemTy { binder_value = TAdt ({ builtin = None; _ } as adt); _ } ->
          pp_adt env ~turbofish:true fmt adt
      | ImplElemTy { binder_value = ty; _ } ->
          Format.fprintf fmt "<%a>" (pp_ty env) ty
      | ImplElemTrait (_, { binder_value = { id; generics }; _ }, _) -> (
          let { item_meta; _ } : UllbcAst.trait_decl =
            Types.TraitDeclId.Map.find id env.fmt_env.crate.trait_decls
          in
          match generics.types with
          | self :: types ->
              Format.fprintf fmt "<%a as %a%a>" (pp_ty env) self (pp_path env)
                item_meta
                (pp_generics env ~turbofish:false)
                { generics with types }
          | [] ->
              failwith
                ("Trait impl has no self type: "
                ^ PrintFmt.pp_to_string (fun fmt ->
                    PrintFmt.pp_name env.fmt_env fmt item_meta.name)))

    (* Prints the function [fun_decl] instantiated with the generic arguments
       [generics], which start with those of its impl, if it is a method; the
       associated types of the impl are resolved by [normalize] *)
    let pp_fun (env : env) ~(generics : Types.generic_args)
        ~(normalize :
           < visit_ty : unit -> Types.ty -> Types.ty
           ; visit_trait_decl_ref :
               unit -> Types.trait_decl_ref -> Types.trait_decl_ref
           ; .. >) (fmt : Format.formatter)
        ({ item_meta; _ } : UllbcAst.fun_decl) : unit =
      let types = generics.types in
      let subst (params : Types.generic_params) =
        let ty_sb_subst id = List.nth types (Types.TypeVarId.to_int id) in
        let tr_sb_subst id _ =
          (List.nth generics.trait_refs (Types.TraitClauseId.to_int id))
            .binder_value
            .kind
        in
        let subst =
          Substitute.(
            subst_at_binder_zero
              { empty_free_sb_subst with ty_sb_subst; tr_sb_subst })
        in
        (subst, List.drop (List.length params.types) types)
      in
      let own_types =
        match List.rev item_meta.name with
        | PeIdent (method_, _) :: PeImpl impl :: _ ->
            let impl, own_types =
              match impl with
              | Types.ImplElemTy ({ binder_params; binder_value } as b) ->
                  let subst, own_types = subst binder_params in
                  ( Types.ImplElemTy
                      {
                        b with
                        binder_value =
                          normalize#visit_ty ()
                            (Substitute.ty_substitute subst binder_value);
                      },
                    own_types )
              | Types.ImplElemTrait
                  (id, ({ binder_params; binder_value } as b), x) ->
                  let subst, own_types = subst binder_params in
                  let binder_value =
                    normalize#visit_trait_decl_ref ()
                      (Substitute.trait_decl_ref_substitute subst binder_value)
                  in
                  ( Types.ImplElemTrait (id, { b with binder_value }, x),
                    own_types )
            in
            Format.fprintf fmt "%a::%s" (pp_impl env) impl method_;
            own_types
        | _ ->
            pp_path env fmt item_meta;
            types
      in
      pp_generics env ~turbofish:true fmt
        (TypesUtils.mk_generic_args_from_types own_types)
  end
end
