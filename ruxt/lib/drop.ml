open Charon
open Soteria_rust_lib
module State = Summary.State
module Typed = Summary.Typed

(** {2 Which types need drop} *)

type needs_drop = No | Yes | Unknown

module Ty_map = Map.Make (struct
  type t = Types.ty

  let compare = Types.compare_ty
  let pp = Types.pp_ty
  let show = Types.show_ty
end)

type impl = { fun_decl : UllbcAst.fun_decl; dangling : TraitImpl.dangling }

(* The drop glues and [Drop] impls of the crate. Charon only translates the drop
   glue of the types that the crate drops. The drop of other types is run from
   their structure instead. *)
type t = {
  glues : UllbcAst.fun_decl Types.TypeDeclId.TreeMap.t;
  impls : impl Types.TypeDeclId.TreeMap.t;  (** The [Drop] impls of the crate *)
  needs_drop : needs_drop Ty_map.t;
      (** Whether dropping values of a type that may be dropped does anything *)
}

let trait_lang_item ({ src; _ } : UllbcAst.fun_decl) =
  match src with
  | TraitImplFun (_, decl, _, _) ->
      (Crate.get_trait_decl decl).item_meta.lang_item
  | _ -> None

let is_glue fun_decl = trait_lang_item fun_decl = Some RustcLangItemDestruct
let is_impl fun_decl = trait_lang_item fun_decl = Some RustcLangItemDrop

(* Whether a function is a drop glue or a [Drop] impl *)
let is_drop fun_decl = is_glue fun_decl || is_impl fun_decl

let join_drop x y =
  match (x, y) with
  | Unknown, _ | _, Unknown -> Unknown
  | Yes, _ | _, Yes -> Yes
  | No, No -> No

let adt_lang_item (adt : Types.type_decl_ref) =
  (Crate.get_adt_raw adt.id).item_meta.lang_item

let is_manually_drop adt =
  adt_lang_item adt = Some Types.RustcLangItemManuallyDrop

let is_unsized ty = not ([%matches? Layout.NoneKind] (Layout.dst_kind ty))

let adt_field_tys (adt : Types.type_decl_ref) =
  let tys fields = List.map (fun (f : Types.field) -> f.field_ty) fields in
  match (Crate.get_adt adt).kind with
  | Struct fields -> tys fields
  | Enum variants ->
      List.concat_map (fun (v : Types.variant) -> tys v.fields) variants
  | _ -> []

(* Whether dropping a value of type [ty] does anything. A type with a [Drop]
   impl that was not translated, and that has no glue to run it, is [Unknown];
   the drop of a type without a [Drop] impl is that of its fields. *)
let max_depth = 64

let rec needs_drop ?(seen = []) drops (ty : Types.ty) =
  let aux = needs_drop ~seen:(ty :: seen) in
  let all tys =
    List.fold_left (fun acc ty -> join_drop acc (aux drops ty)) No tys
  in
  if List.compare_length_with seen max_depth > 0 then Unknown
  else if List.exists (Types.equal_ty ty) seen then No
  else
    match ty with
    | TAdt { builtin = Some TTuple; generics = { types; _ }; _ } -> all types
    | TAdt { id; builtin = Some TBox; _ }
      when Types.TypeDeclId.TreeMap.mem id drops.glues ->
        Yes
    | TAdt { builtin = Some TBox; generics = { types; _ }; _ } ->
        let pointee = List.hd types in
        if is_unsized pointee then Unknown
        else join_drop Yes (aux drops pointee)
    | TAdt { builtin = Some _; _ } -> No
    | TAdt adt when is_manually_drop adt -> No
    | TAdt adt -> (
        let glue = Types.TypeDeclId.TreeMap.mem adt.id drops.glues in
        if (Crate.get_adt_raw adt.id).has_drop_impl then
          if glue || Types.TypeDeclId.TreeMap.mem adt.id drops.impls then Yes
          else Unknown
        else
          match all (adt_field_tys adt) with
          (* The glue of a type is generic: it may do nothing for this instance,
             but it does settle what we could not see. *)
          | Unknown when glue -> Yes
          | fields -> fields)
    | TArray (ty, _, _) -> aux drops ty
    | TTraitType _ | TDynTrait _ | TSlice _ -> Unknown
    (* A value of a type variable is opaque, and owned until dropped *)
    | TVar (Free _) -> Yes
    | _ -> No

(* The types that a value of type [ty] is dropped through, when it needs drop *)
let dropped_tys (ty : Types.ty) =
  match ty with
  | TAdt { builtin = Some TTuple; generics = { types; _ }; _ } -> types
  | TAdt { builtin = Some TBox; generics = { types; _ }; _ } ->
      [ List.hd types ]
  | TAdt { builtin = Some _; _ } -> []
  | TAdt adt -> adt_field_tys adt
  | TArray (ty, _, _) -> [ ty ]
  | _ -> []

(* Whether dropping a value of type [ty] may run a [Drop] impl, which may panic.
   Those of the types that type variables stand for are up to the client. *)
let rec may_run_impl ?(seen = []) (ty : Types.ty) =
  if List.compare_length_with seen max_depth > 0 then true
  else if List.exists (Types.equal_ty ty) seen then false
  else
    let fields () =
      List.exists (may_run_impl ~seen:(ty :: seen)) (dropped_tys ty)
    in
    match ty with
    | TTraitType _ | TDynTrait _ | TSlice _ -> true
    | TAdt { builtin = Some _; _ } -> fields ()
    | TAdt adt when is_manually_drop adt -> false
    | TAdt adt ->
        let decl = Crate.get_adt_raw adt.id in
        decl.has_drop_impl || [%matches? Types.Opaque] decl.kind || fields ()
    | _ -> fields ()

(* The drops of the crate, where [needs_drop] is computed for the types [tys]
   and the types they are dropped through, up to the depth at which [needs_drop]
   gives up *)
let get tys =
  let add (fun_decl : UllbcAst.fun_decl) v map =
    match List.hd fun_decl.signature.inputs with
    | TRef (_, TAdt { id; _ }, _) -> Types.TypeDeclId.TreeMap.add id v map
    | _ -> map
  in
  let empty = Types.TypeDeclId.TreeMap.empty in
  let drops =
    Types.FunDeclId.Map.fold
      (fun _ fun_decl drops ->
        if is_glue fun_decl then
          { drops with glues = add fun_decl fun_decl drops.glues }
        else if is_impl fun_decl then
          let dangling =
            match fun_decl.src with
            | TraitImplFun (impl_ref, _, _, _) ->
                TraitImpl.may_dangle (Crate.get_trait_impl_raw impl_ref.id)
            | _ -> failwith "Expected a Drop impl to be a trait impl method"
          in
          { drops with impls = add fun_decl { fun_decl; dangling } drops.impls }
        else drops)
      (Crate.get_crate ()).fun_decls
      { glues = empty; impls = empty; needs_drop = Ty_map.empty }
  in
  (* Breadth-first, so that a type is reached at its smallest depth *)
  let rec visit depth tys map =
    if List.is_empty tys || depth > max_depth then map
    else
      let map, next =
        List.fold_left
          (fun (map, next) ty ->
            if Ty_map.mem ty map then (map, next)
            else
              let needs = needs_drop drops ty in
              let next = if needs = Yes then dropped_tys ty @ next else next in
              (Ty_map.add ty needs map, next))
          (map, []) tys
      in
      visit (depth + 1) next map
  in
  { drops with needs_drop = visit 0 tys Ty_map.empty }

(* Types beyond the depth at which [needs_drop] gives up are not computed *)
let needs_drop drops ty =
  Option.value ~default:Unknown (Ty_map.find_opt ty drops.needs_drop)

(* Whether the drop of [ty] is known *)
let known drops ty = needs_drop drops ty <> Unknown

(* The generic arguments of the [Drop] impl [fun_decl] of the ADT [ty]: the
   types that the parameters of the impl stand for in [ty], and for each clause
   of the impl, the trait ref of [ty] that proves the same predicate. [None]
   when the impl has const parameters, or a clause that [ty] does not prove.
   Within the binder of a clause, the parameters of the impl are bound at level
   1. *)
let impl_generics (fun_decl : UllbcAst.fun_decl) (ty : Types.ty) =
  let ( let* ) x f = match x with Some x -> f x | None -> None in
  let ( let+ ) x f = Option.map f x in
  let* impl_ref =
    match fun_decl.src with
    | TraitImplFun (impl_ref, _, _, _) -> Some impl_ref
    | _ -> None
  in
  let impl = Crate.get_trait_impl_raw impl_ref.id in
  let params = impl.generics in
  let* self, ty_refs =
    match (impl.impl_trait.generics.types, ty) with
    | [ self ], TAdt { generics; _ } when params.const_generics = [] ->
        Some (self, generics.trait_refs)
    | _ -> None
  in
  let* binds = Types.match_ty self ty in
  let* types =
    List.fold_right
      (fun (param : Types.type_param) acc ->
        let* acc = acc in
        let+ ty = List.assoc_opt (Types.Bound (0, param.index)) binds in
        ty :: acc)
      params.types (Some [])
  in
  let args : Types.generic_args =
    {
      TypesUtils.empty_generic_args with
      regions = List.map (fun _ -> Types.RErased) params.regions;
      types;
    }
  in
  let subst =
    Substitute.make_subst_from_generics
      { params with trait_clauses = [] }
      args Self
  in
  let same (p : Types.trait_decl_ref) (q : Types.trait_decl_ref) =
    p.id = q.id
    && List.equal Types.equal_ty
         (List.map Substitute.erase_regions p.generics.types)
         (List.map Substitute.erase_regions q.generics.types)
  in
  let+ trait_refs =
    List.fold_right
      (fun (clause : Types.trait_param) acc ->
        let* acc = acc in
        let clause =
          Substitute.st_substitute_visitor#visit_region_binder
            Substitute.st_substitute_visitor#visit_trait_decl_ref subst
            clause.trait
        in
        let+ proof =
          List.find_opt
            (fun (r : Types.poly_trait_ref) ->
              same clause.binder_value r.binder_value.trait_decl_ref)
            ty_refs
        in
        proof :: acc)
      params.trait_clauses (Some [])
  in
  { args with trait_refs }

(* Whether the drop of [ty] can be run from its structure, rather than by its
   glue. The boxes it drops then go through [drop_box], which ends cycles of
   boxes; the glue runs in the interpreter, which does not. *)
let structural drops (ty : Types.ty) =
  let known tys = List.for_all (known drops) tys in
  match ty with
  | TAdt { builtin = Some TBox; generics = { types; _ }; _ } ->
      known [ List.hd types ]
  | TAdt ({ id; builtin = None; _ } as adt) ->
      (if (Crate.get_adt_raw id).has_drop_impl then
         match Types.TypeDeclId.TreeMap.find_opt id drops.impls with
         | Some { fun_decl; _ } -> Option.is_some (impl_generics fun_decl ty)
         | None -> false
       else true)
      && known (adt_field_tys adt)
  | _ -> true

(** {2 Running drops} *)

module Make (M : sig
  include
    Soteria.Sym_states.State_monad.S
      with module Value = Rustsymex.Value
       and type st = State.SM.st * Summary.Value.t list

  val lift : 'a Rustsymex.t -> 'a t
  val lift_state : 'a State.SM.t -> 'a t
  val forget : Summary.Value.t -> unit t

  val box :
    Types.ty ->
    Summary.Value.t ->
    (Summary.Value.t, Error.with_trace, State.syn list) Result.t

  val free :
    ?heap:bool ->
    Summary.Value.t ->
    (unit, Error.with_trace, State.syn list) Result.t

  val exec_fn_ptr :
    Types.fn_ptr ->
    Summary.Value.t list ->
    (Summary.Value.t, Error.with_trace, State.syn list) Result.t
end) =
struct
  open M.Syntax

  let ( let**^ ) x f = M.Result.bind f (M.lift_state x)
  let ( let++^ ) x f = M.Result.map f (M.lift_state x)

  (* Executes [<ty as Destruct>::drop_glue(ptr)] like a drop desugared by
     Charon, where [drop_glue] is the drop glue of the ADT [ty], or the method
     of its [Drop] impl: its impl is instantiated with [generics]. The impl of a
     drop glue has the generics of [ty], which carry the [Destruct] impls of the
     type parameters. *)
  let exec_drop_glue (drop_glue : UllbcAst.fun_decl) ~generics (ty : Types.ty)
      ptr =
    match (drop_glue.src, ty) with
    | TraitImplFun (impl_ref, trait_decl_ref, method_id, _), TAdt _ ->
        let trait_decl_ref =
          {
            trait_decl_ref with
            generics = { trait_decl_ref.generics with types = [ ty ] };
          }
        in
        let trait_ref : Types.trait_ref =
          { kind = TraitImpl { impl_ref with generics }; trait_decl_ref }
        in
        let fn_ptr : Types.fn_ptr =
          {
            kind = TraitMethod (trait_ref, method_id);
            generics =
              { TypesUtils.empty_generic_args with regions = [ RErased ] };
          }
        in
        M.exec_fn_ptr fn_ptr [ ptr ]
    | _ -> failwith "Expected the drop glue of an ADT"

  let layout_of ty =
    M.lift_state
    @@ State.with_pointers_sym
    @@ State.Sptr.DecayMap.SM.lift_layout
         (let open Layout.SM.Syntax in
          let*^ trace = Rustsymex.get_trace () in
          let+- err = Layout.layout_of ty in
          Error.log_at trace err;
          Error.decorate trace err)

  (* Drops the value at [ptr] in place, like [std::ptr::drop_in_place]: its
     [Drop] impl runs first, then its fields are dropped in place, so the value
     keeps its address and its allocation is alive while it is dropped.

     [effects] counts the steps of the drop so far that may change the state:
     running a [Drop] impl or a glue, dropping an opaque value, and freeing a
     box; the count after the drop is returned. [boxes] holds the boxes whose
     contents are being dropped, with the count when their drop started. *)
  let rec drop_place ~boxes ~effects drops (ty : Types.ty) ptr =
    match needs_drop drops ty with
    | No -> M.Result.ok effects
    | Unknown ->
        let**^ v = State.load (Summary.Value.as_ptr ptr) ty in
        let+ () = M.forget v in
        Compo_res.ok effects
    | Yes -> (
        match ty with
        | TAdt { id; generics; _ }
          when Types.TypeDeclId.TreeMap.mem id drops.glues
               && not (structural drops ty) ->
            let++ _ =
              exec_drop_glue
                (Types.TypeDeclId.TreeMap.find id drops.glues)
                ~generics ty ptr
            in
            effects + 1
        | TAdt { builtin = Some TBox; generics = { types; _ }; _ } ->
            let**^ v = State.load (Summary.Value.as_ptr ptr) ty in
            let box_ptr, _, _ = Value_codec.unwrap_box (Typed.cast v) in
            drop_box ~boxes ~effects drops (List.hd types)
              (Summary.Value.of_ptr box_ptr)
        | TAdt { id; _ } when Types.TypeDeclId.TreeMap.mem id drops.impls -> (
            let { fun_decl; _ } =
              Types.TypeDeclId.TreeMap.find id drops.impls
            in
            match impl_generics fun_decl ty with
            | Some generics ->
                let** _ = exec_drop_glue fun_decl ~generics ty ptr in
                drop_fields ~boxes ~effects:(effects + 1) drops ty ptr
            (* Forgetting the value would not match the witness, whose drop runs
               the impl *)
            | None -> M.vanish ())
        | TVar (Free id) ->
            let**^ v = State.load (Summary.Value.as_ptr ptr) ty in
            let++^ () = State.drop_opaque id v in
            effects + 1
        | _ -> drop_fields ~boxes ~effects drops ty ptr)

  (* Drops the fields of the value at [ptr] in place, those of its current
     variant for an enum *)
  and drop_fields ~boxes ~effects drops ty ptr =
    let ptr_f = Summary.Value.as_ptr ptr in
    let** layout = layout_of ty in
    let** variant =
      match (layout.fields, ty) with
      | Enum _, TAdt adt ->
          let**^ discr = State.load_discriminant ptr_f ty in
          let* variant =
            M.lift (Value_codec.variant_for_discriminant discr adt)
          in
          M.Result.ok (Some variant.id)
      | _ -> M.Result.ok None
    in
    match layout.fields with
    (* The type is uninhabited *)
    | Primitive -> M.Result.ok effects
    | _ ->
        Value_codec.iter_fields ?variant layout ty
        |> Iter.to_list
        |> M.Result.fold_list ~init:effects ~f:(fun effects (field_ty, ofs) ->
            let**^ field_ptr = State.Sptr.offset ofs (Typed.Ptr.ptr_of ptr_f) in
            drop_place ~boxes ~effects drops field_ty
              (Summary.Value.of_ptr (Typed.Ptr.of_ptr_t field_ptr)))

  (* Drops the contents of a box in place, then frees it. A box whose contents
     are already being dropped is part of a cycle of boxes, whose drop recurses
     until the stack overflows: the program aborts, which is not undefined
     behaviour. When nothing changed the state since the box was last entered,
     the drop repeats itself from there on, and the path vanishes; otherwise the
     cycle is dropped again, as its [Drop] impls may cause undefined behaviour
     when they run again. *)
  and drop_box ~boxes ~effects drops ty ptr =
    (* Pointers to the same address may differ in their borrow tags *)
    let same_address p q =
      let p = Typed.Ptr.ptr_of (Summary.Value.as_ptr p) in
      let q = Typed.Ptr.ptr_of (Summary.Value.as_ptr q) in
      Typed.Infix.(
        Typed.Ptr.loc p
        ==@ Typed.Ptr.loc q
        &&@ (Typed.Ptr.ofs p ==@ Typed.Ptr.ofs q))
    in
    let repeats =
      List.fold_left
        (fun acc (box, since) ->
          if since = effects then Typed.Infix.(acc ||@ same_address box ptr)
          else acc)
        Typed.v_false boxes
    in
    M.branch_on repeats ~then_:M.vanish ~else_:(fun () ->
        let** effects =
          drop_place ~boxes:((ptr, effects) :: boxes) ~effects drops ty ptr
        in
        let++ () = M.free ~heap:true ptr in
        effects + 1)

  let drop_place drops ty ptr =
    let++ _ = drop_place ~boxes:[] ~effects:0 drops ty ptr in
    ()

  (* Drops a value like [std::mem::drop]: the value is moved to a fresh place,
     where it is dropped *)
  let drop_value drops ty v =
    match needs_drop drops ty with
    | No -> M.Result.ok ()
    | Unknown ->
        let* () = M.forget v in
        M.Result.ok ()
    | Yes ->
        let** ptr = M.box ty v in
        let** () = drop_place drops ty ptr in
        M.free ptr
end
