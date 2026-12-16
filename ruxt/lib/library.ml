open Charon
open Soteria.Soteria_std
open Syntaxes.FunctionWrap
module Config_ = Config
module Interp_ = Interp
open Soteria_rust_lib
module Config = Config_
module Interp = Interp_
open Result.Syntax

type t = {
  constructors : (Wrapper.t * Types.ty list) list;
  fun_decls : (Wrapper.t * Types.ty list) list;
}

(* The functions left out of the library for their generics *)
let skipped_fns = "ruxt.skipped-fns"
let empty = { constructors = []; fun_decls = [] }

let union l l' =
  {
    constructors = l.constructors @ l'.constructors;
    fun_decls = l.fun_decls @ l'.fun_decls;
  }

(* Trait methods can be called by safe code, except for [Drop::drop]; closures
   are not part of the API *)
let is_callable : UllbcAst.fun_source -> bool = function
  | NormalFun | InherentImplFun _ -> true
  | TraitImplFun (impl_ref, decl, _, _) -> (
      (Crate.get_trait_decl decl).item_meta.lang_item <> Some RustcLangItemDrop
      &&
      match (Crate.get_trait_impl_raw impl_ref.id).src with
      | BuiltinTraitImpl -> false
      | _ -> true)
  | _ -> false

let can_infer ({ src; item_meta; signature; generics; _ } : UllbcAst.fun_decl) =
  is_callable src
  && item_meta.is_local
  && (not signature.is_unsafe)
  && (item_meta.attr_info.exported || not (Config.get ()).only_public)
  &&
  match Bounds.unsupported_generics generics with
  | [] -> true
  | unsupported ->
      Soteria.Stats.As_ctx.push_str skipped_fns
        (Fmt.str "%a: %s" Crate.pp_name item_meta.name
           (String.concat ", " unsupported));
      false

let is_constructor op =
  let inputs, _ = Wrapper.signature op in
  List.for_all Summary.Context.is_client_ty
    (List.concat_map Types.leaves inputs)

(* The structs whose fields a client may access, at their generic parameters:
   those that it can name, which take no lifetimes, and whose type parameters
   are bounded by derivable traits at most; each with whether a client outside
   the crate is barred from building it, as it is non-exhaustive *)
let client_structs () =
  let only_public = (Config.get ()).only_public in
  let non_exhaustive : Meta.attribute -> bool = function
    | AttrBuiltin (RustcAttributeKindNonExhaustive _) -> true
    | _ -> false
  in
  Types.TypeDeclId.Map.bindings (Crate.get_crate ()).type_decls
  |> List.filter_map
       (fun (id, ({ item_meta; generics; kind; _ } : Types.type_decl)) ->
         match kind with
         | Struct _
           when item_meta.is_local
                && (item_meta.attr_info.exported || not only_public)
                && List.is_empty generics.regions
                && List.is_empty (Bounds.unsupported_generics generics)
                && not
                     (List.exists
                        (fun c -> Option.is_some (Bounds.unsafe_bound c))
                        generics.trait_clauses) ->
             let adt : Types.type_decl_ref =
               {
                 id;
                 generics = TypesUtils.generic_args_of_params () generics;
                 builtin = None;
               }
             in
             let closed =
               only_public
               && List.exists non_exhaustive item_meta.attr_info.attributes
             in
             Some (adt, closed)
         | _ -> None)

(* Whether a client accesses the field [f]: it is public, as private fields
   guard the invariants of their struct, even within its crate, and it holds no
   references *)
let client_field (f : Types.field) =
  f.attr_info.public
  && not (List.exists [%matches? Types.TRef _] (Types.parts f.field_ty))

(* The structs of [structs] that a client builds with a literal: those whose
   fields it all accesses, unless it is barred from building them *)
let literals structs =
  List.filter_map
    (fun (adt, closed) ->
      if (not closed) && List.for_all client_field (Crate.as_struct adt) then
        Some adt
      else None)
    structs

(* The fields of [structs] that a client accesses, with their types *)
let client_fields structs =
  ListLabels.concat_map structs ~f:(fun (adt, _) ->
      Crate.as_struct adt
      |> List.mapi (fun i f -> (Types.FieldId.of_int i, f))
      |> List.filter_map (fun (id, (f : Types.field)) ->
          if client_field f then Some (adt, id, f.field_ty) else None))

module Impls = Stdlib.Map.Make (struct
  type t = Types.TraitImplId.id list

  let compare = List.compare Types.TraitImplId.compare_id
end)

(* The operations on the fields [fields], built by [op], each admitted given its
   field type by [admits] *)
let field_ops op admits fields =
  ListLabels.map fields ~f:(fun (adt, field, ty) ->
      ([], admits ty, op adt field))

(* A field is read when it is [Copy] *)
let getters = field_ops Wrapper.getter (fun ty _ copy -> Copy.mem copy ty)

(* A field is assigned when the drop of its old value is known *)
let setters = field_ops Wrapper.setter (fun ty drops _ -> Drop.known drops ty)

(* The literals of the structs [structs] *)
let literal_ops structs =
  List.map (fun adt -> ([], (fun _ _ -> true), Wrapper.literal adt)) structs

(* The calls of the functions of the crate, of each of their instances *)
let functions () =
  Types.FunDeclId.Map.bindings (Crate.get_crate ()).fun_decls
  |> List.filter (fun (_, f) -> (not (Drop.is_drop f)) && can_infer f)
  |> List.concat_map (fun (_, f) -> Bounds.instances f)
  |> List.map (fun (impls, f) -> (impls, (fun _ _ -> true), Wrapper.of_fun f))

(* The operations of [ops] that the library admits, given their drops [drops]
   and [Copy] types [copy], with the impls that they use *)
let admitted drops copy ops =
  List.filter_map
    (fun (impls, admits, op) ->
      if admits drops copy then Some (impls, op) else None)
    ops

(* The library of the operations [ops] *)
let of_ops wrap ops =
  let constructors, fun_decls = List.partition is_constructor ops in
  {
    constructors = List.map wrap constructors;
    fun_decls = List.map wrap fun_decls;
  }

(* The name of an instance: the impls that it uses *)
let instance_name impls =
  let name id = (Crate.get_trait_impl_raw id).item_meta.name in
  String.concat ", "
    (List.map (fun id -> Fmt.str "%a" Crate.pp_name (name id)) impls)

(* The library of the functions without instances and of the operations of the
   language, such as struct literals and field reads, and a library for each
   instance of the functions with unsafe-trait bounds, with its name *)
let get () : t * (string * t) list =
  (* The functions run before the operations of the language in a pass:
     [by_impls] reverses them *)
  let ops =
    let structs = client_structs () in
    let fields = client_fields structs in
    literal_ops (literals structs)
    @ getters fields
    @ setters fields
    @ functions ()
  in
  (* The types that the wrappers of [ops] may drop or read: those of the
     signatures and their parts. The components of tuples and boxes are dropped
     separately when they are split, and the pointees of the references within
     them are dropped from their places. *)
  let tys =
    ListLabels.concat_map ops ~f:(fun (_, _, op) ->
        let inputs, output = Wrapper.signature op in
        List.concat_map Types.parts (output :: inputs))
  in
  let drops = Drop.get tys and copy = Copy.get tys in
  let ops = admitted drops copy ops in
  let library = of_ops (Wrapper.make drops copy) in
  (* The operations, by the impls that they use *)
  let by_impls =
    ListLabels.fold_left ops ~init:Impls.empty ~f:(fun by_impls (impls, op) ->
        Impls.add_to_list impls op by_impls)
  in
  let base = Option.value ~default:[] (Impls.find_opt [] by_impls) in
  let instances = Impls.bindings (Impls.remove [] by_impls) in
  ( library base,
    List.map (fun (impls, is) -> (instance_name impls, library is)) instances )

(* The state of an analysis: summaries found so far, functions that have run on
   its visited summaries, and those that have joined since its last pass *)
type state = { summ_ctx : Summary.Context.t; seen : t; unseen : t }

(* The state before any analysis: the context holds summaries that we trust *)
let start () =
  { summ_ctx = Summary.Context.init (); seen = empty; unseen = empty }

(* Stage the summaries of [wrappers] on the inputs with an unvisited summary *)
let stage_summaries ~fuel ~on_bugs summ_ctx wrappers =
  (* Infer summaries and prune summary context *)
  Monad.ResultM.fold_list wrappers ~init:summ_ctx
    ~f:(fun summ_ctx (wrapper, tys) ->
      let+ summ_ctx =
        let@ () =
          L.with_section
            (Fmt.str "Inferring summary for %a" Wrapper.pp_name wrapper)
        in
        (* Iterate over snapshot of current summary context *)
        let snapshot = Summary.Context.iter_summs tys summ_ctx in
        Monad.ResultM.fold_iter snapshot ~init:summ_ctx
          ~f:(fun summ_ctx inputs ->
            (* Stage update to summary context with inferred summaries *)
            let outputs, bugs = Wrapper.exec ~fuel wrapper inputs in
            let+ () = on_bugs bugs in
            ListLabels.fold_left outputs ~init:summ_ctx
              ~f:(fun ctx (ty, summ) -> Summary.Context.stage ty summ ctx))
      in
      L.with_section "Current summary context" (fun () ->
          L.debug (fun m -> m "%a" Summary.Context.pp summ_ctx));
      summ_ctx)

(* Add the functions of [library] to the analysis, and run its constructors. The
   functions already there no longer run on the summaries found so far, even on
   those of the last pass: they are out of passes, and an analysis that adds
   different functions to the same state would otherwise repeat their work. *)
let init_summaries ~fuel ~on_bugs { summ_ctx; seen; unseen } library =
  let+ summ_ctx =
    let summ_ctx = Summary.Context.visit_all summ_ctx in
    stage_summaries ~fuel ~on_bugs summ_ctx library.constructors
  in
  let summ_ctx = Summary.Context.commit summ_ctx in
  { summ_ctx; seen; unseen = union unseen library }

(* A pass over the functions of the analysis, where those that have just joined
   run on every input, and the others on the inputs with an unvisited summary *)
let infer_summaries ~fuel ~on_bugs { summ_ctx; seen; unseen } =
  let* summ_ctx = stage_summaries ~fuel ~on_bugs summ_ctx seen.fun_decls in
  let+ summ_ctx =
    let summ_ctx = Summary.Context.unvisit_all summ_ctx in
    stage_summaries ~fuel ~on_bugs summ_ctx unseen.fun_decls
  in
  let summ_ctx = Summary.Context.commit summ_ctx in
  { summ_ctx; seen = union seen unseen; unseen = empty }

(* Perform a bounded number [passes] of inference passes over [library],
   starting from the analysis [state] *)
let analyse ~fuel ~on_bugs ~passes state library =
  let rec find_unsoundness passes state =
    if passes <= 0 then Result.ok state (* Fuel exhausted *)
    else (* Pass over the library and update the summary context *)
      let* state = infer_summaries ~fuel ~on_bugs state in
      find_unsoundness (passes - 1) state
  in
  let* state = init_summaries ~fuel ~on_bugs state library in
  find_unsoundness passes state
