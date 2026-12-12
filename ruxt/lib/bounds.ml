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
