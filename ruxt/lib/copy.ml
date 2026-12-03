open Charon
open Soteria_rust_lib

module Ty_set = Set.Make (struct
  type t = Types.ty

  let compare = Types.compare_ty
end)

(** The types that are known to be [Copy] *)
type t = Ty_set.t

(* The self types of the impls of [Copy] in the crate, by the ADT they are for.
   An impl is only kept when its where-clauses are on its type parameters, which
   [is_copy] checks to be [Copy], and on traits that they are then known to
   implement, including [Destruct], which all types implement. Within the binder
   of a clause, the parameters of the impl are bound at level 1. *)
let copy_impls () =
  let lang_item id = (Crate.get_trait_decl_raw id).item_meta.lang_item in
  let known =
    [
      Some Types.RustcLangItemCopy;
      Some RustcLangItemClone;
      Some RustcLangItemSized;
      Some RustcLangItemMetaSized;
      Some RustcLangItemPointeeSized;
      Some RustcLangItemDestruct;
    ]
  in
  UllbcAst.TraitImplId.Map.fold
    (fun _ (impl : UllbcAst.trait_impl) map ->
      match impl.impl_trait.generics.types with
      | [ (TAdt { id; builtin = None; _ } as self) ]
        when (not impl.is_negative)
             && lang_item impl.impl_trait.id = Some RustcLangItemCopy
             && List.for_all
                  (fun (clause : Types.trait_param) ->
                    let trait = clause.trait.binder_value in
                    List.mem (lang_item trait.id) known
                    && [%matches? [ Types.TVar (Bound (1, _)) ]]
                         trait.generics.types)
                  impl.generics.trait_clauses ->
          Types.TypeDeclId.TreeMap.update id
            (fun selves -> Some (self :: Option.value ~default:[] selves))
            map
      | _ -> map)
    (Crate.get_crate ()).trait_impls Types.TypeDeclId.TreeMap.empty

(* Whether [ty] is [Copy], erring on the side of [false]: an ADT is only [Copy]
   when it is an instance of the self type of one of [impls], where each type
   variable stands for a single type, which is [Copy] *)
let rec is_copy impls (ty : Types.ty) =
  match ty with
  | TScalar _ | TRawPtr _ | TRef (_, _, RShared) | TFnPtr _ -> true
  | TAdt { builtin = Some TTuple; generics = { types; _ }; _ } ->
      List.for_all (is_copy impls) types
  | TAdt { id; builtin = None; _ } ->
      Types.TypeDeclId.TreeMap.find_opt id impls
      |> Option.value ~default:[]
      |> List.exists (fun self ->
          match Types.match_ty self ty with
          | Some binds ->
              List.for_all
                (fun (var, ty) ->
                  is_copy impls ty
                  && List.for_all
                       (fun (var', ty') -> var <> var' || Types.equal_ty ty ty')
                       binds)
                binds
          | None -> false)
  | TArray (ty, _, _) -> is_copy impls ty
  | _ -> false

(* The types of [tys] that are [Copy] *)
let get tys : t =
  let impls = copy_impls () in
  Ty_set.of_list (List.filter (is_copy impls) tys)

(* Only the types given to [get] are known *)
let mem (copy : t) ty = Ty_set.mem ty copy
