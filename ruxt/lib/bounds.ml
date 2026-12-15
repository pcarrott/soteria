open Charon
open Soteria_rust_lib

(* The trait bounds on type variables that are supported: those of the std
   traits that can be derived, whose methods the analysis gives up on calling. A
   witness implements them, with their supertraits, by methods that are never
   called. *)
let derivable =
  [
    ("core::clone::Clone", [], "fn clone(&self) -> Self");
    ("core::cmp::PartialEq", [], "fn eq(&self, _: &Self) -> bool");
    ("core::cmp::Eq", [ "core::cmp::PartialEq" ], "");
    ( "core::cmp::PartialOrd",
      [ "core::cmp::PartialEq" ],
      "fn partial_cmp(&self, _: &Self) -> Option<core::cmp::Ordering>" );
    ( "core::cmp::Ord",
      [ "core::cmp::Eq"; "core::cmp::PartialOrd" ],
      "fn cmp(&self, _: &Self) -> core::cmp::Ordering" );
    ("core::hash::Hash", [], "fn hash<H: core::hash::Hasher>(&self, _: &mut H)");
    ("core::default::Default", [], "fn default() -> Self");
    ( "core::fmt::Debug",
      [],
      "fn fmt(&self, _: &mut core::fmt::Formatter<'_>) -> core::fmt::Result" );
  ]

let trait_name (trait : Types.trait_decl_ref) =
  Fmt.str "%a" Crate.pp_name (Crate.get_trait_decl trait).item_meta.name

(* The type variable that the clause bounds by a derivable trait, if the clause
   is on a type variable alone, and the trait's name *)
let derivable_bound (clause : Types.trait_param) =
  let trait = clause.trait.binder_value in
  let name = trait_name trait in
  match trait.generics.types with
  | (TVar (Free id | Bound (1, id)) as self) :: others
    when List.exists (fun (n, _, _) -> n = name) derivable
         && List.for_all (Types.equal_ty self) others ->
      Some (id, name)
  | _ -> None

(* The traits named [names], with their supertraits *)
let rec with_supertraits names =
  List.concat_map
    (fun name ->
      let _, supers, _ = List.find (fun (n, _, _) -> n = name) derivable in
      name :: with_supertraits supers)
    names
  |> List.sort_uniq String.compare

let pp_impl pp_self ft (self, name) =
  let _, _, fn = List.find (fun (n, _, _) -> n = name) derivable in
  if fn = "" then Fmt.pf ft "@,impl %s for %a {}" name pp_self self
  else
    Fmt.pf ft "@,@[<v 4>impl %s for %a {@,%s {@,    unreachable!()@,}@]@,}" name
      pp_self self fn

(* The type variable that the clause bounds by an unsafe trait, if the clause is
   on a type variable alone. A client cannot implement an unsafe trait without
   upholding a contract that the analysis cannot check, so the type variable is
   instantiated by each of the crate's impls of the trait instead. *)
let unsafe_bound (clause : Types.trait_param) =
  let trait = clause.trait.binder_value in
  match trait.generics with
  | {
   types = [ TVar (Free id | Bound (1, id)) ];
   regions = [];
   const_generics = [];
   trait_refs = [];
  }
    when (Crate.get_trait_decl trait).is_unsafe ->
      Some id
  | _ -> None

let is_destruct (clause : Types.trait_param) =
  (Crate.get_trait_decl clause.trait.binder_value).item_meta.lang_item
  = Some RustcLangItemDestruct

(* The impls of the crate for the trait of [clause], other than those with const
   generics or bounds besides [Destruct] *)
let local_impls (clause : Types.trait_param) =
  let trait = clause.trait.binder_value in
  Types.TraitImplId.Map.fold
    (fun _ (impl : GAst.trait_impl) acc ->
      if
        Types.TraitDeclId.equal_id impl.impl_trait.id trait.id
        && impl.item_meta.is_local
        && (not impl.is_negative)
        && List.is_empty impl.generics.const_generics
        && List.for_all is_destruct impl.generics.trait_clauses
      then impl :: acc
      else acc)
    (Crate.get_crate ()).trait_impls []
  |> List.rev

(* Shifts the free type variables and clauses by [types] and [clauses] *)
let shift ~types ~clauses =
  object
    inherit [_] Types.map_ty as super

    method! visit_TVar env =
      function
      | Free id ->
          TVar
            (Free (Types.TypeVarId.of_int (Types.TypeVarId.to_int id + types)))
      | var -> super#visit_TVar env var

    method! visit_Clause env var regions =
      match var with
      | Free id ->
          Clause
            ( Free
                (Types.TraitClauseId.of_int
                   (Types.TraitClauseId.to_int id + clauses)),
              regions )
      | var -> super#visit_Clause env var regions
  end

(* Instantiates the type variable [id] of [args] with the self type of [impl],
   and the clause [clause] with [impl]: the type parameters and clauses of
   [impl] become free ones, numbered from [types] and [clauses] *)
let instantiate ~types ~clauses (args : Types.generic_args) id
    (clause : Types.trait_param) (impl : GAst.trait_impl) =
  let open Substitute in
  let identity =
    (shift ~types ~clauses)#visit_generic_args ()
      (TypesUtils.generic_args_of_params () impl.generics)
  in
  let subst =
    subst_at_binder_zero
    @@ make_sb_subst_from_generics impl.generics identity Self
  in
  (* The clauses of the impl refer to its type parameters under their binder *)
  let impl_args =
    {
      identity with
      trait_refs =
        List.map
          (st_substitute_visitor#visit_region_binder
             st_substitute_visitor#visit_trait_ref subst)
          identity.trait_refs;
    }
  in
  let impl_trait =
    st_substitute_visitor#visit_trait_decl_ref subst impl.impl_trait
  in
  let self = List.hd impl_trait.generics.types in
  let tref : Types.trait_ref =
    {
      kind = TraitImpl { id = impl.def_id; generics = impl_args };
      trait_decl_ref = impl_trait;
    }
  in
  let types' =
    List.mapi
      (fun i ty -> if i = Types.TypeVarId.to_int id then self else ty)
      args.types
  in
  let trait_refs =
    List.mapi
      (fun i (r : Types.trait_ref Types.region_binder) ->
        if i = Types.TraitClauseId.to_int clause.clause_id then
          { r with binder_value = tref }
        else r)
      args.trait_refs
  in
  ( { args with types = types'; trait_refs },
    types + List.length impl.generics.types,
    clauses + List.length impl.generics.trait_clauses )

(* Const generics and type variables with trait bounds, other than the implicit
   [Destruct] bound and derivable bounds, are not supported yet *)
let unsupported_generics (generics : Types.generic_params) =
  let bounds =
    List.filter_map
      (fun (clause : Types.trait_param) ->
        let decl = Crate.get_trait_decl clause.trait.binder_value in
        if
          decl.item_meta.lang_item = Some RustcLangItemDestruct
          || Option.is_some (derivable_bound clause)
          || (Option.is_some (unsafe_bound clause)
             && not (List.is_empty (local_impls clause)))
        then None
        else Some (Fmt.str "%a" Crate.pp_name decl.item_meta.name))
      generics.trait_clauses
  in
  (if List.is_empty generics.const_generics then [] else [ "const generics" ])
  @ List.sort_uniq String.compare bounds

(* The signature of the function [fun_ref], instantiated with its generic
   arguments, with the associated types of the impls resolved *)
let signature (fun_ref : Types.fun_decl_ref) =
  let open Substitute in
  let fun_decl = Crate.get_fun fun_ref.id in
  let subst =
    make_sb_subst_from_generics fun_decl.generics fun_ref.generics Self
  in
  st_substitute_visitor#visit_fun_sig
    (subst_at_binder_zero subst)
    fun_decl.signature
  |> Crate.normalize_visitor#visit_fun_sig ()

(* The instances of [fun_decl] at which it runs, with the impls that they use:
   its type variables bounded by unsafe traits are instantiated with each
   combination of the crate's impls *)
let instances (fun_decl : UllbcAst.fun_decl) :
    (Types.TraitImplId.id list * Types.fun_decl_ref) list =
  let generics = fun_decl.generics in
  let init =
    ( [],
      ( Common.Charon_util.entry_generics fun_decl,
        List.length generics.types,
        List.length generics.trait_clauses ) )
  in
  List.fold_left
    (fun acc clause ->
      match unsafe_bound clause with
      | None -> acc
      | Some id ->
          List.concat_map
            (fun (impls, (args, types, clauses)) ->
              List.map
                (fun (impl : GAst.trait_impl) ->
                  ( impl.def_id :: impls,
                    instantiate ~types ~clauses args id clause impl ))
                (local_impls clause))
            acc)
    [ init ] generics.trait_clauses
  |> List.map (fun (impls, (args, _, _)) ->
      ( List.sort_uniq Types.TraitImplId.compare_id impls,
        ({ id = fun_decl.def_id; generics = args } : Types.fun_decl_ref) ))
