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

(* The structs that a client builds with a literal, at their generic parameters:
   those that it can name, whose fields are all public, which take no lifetimes
   and hold no references, and whose type parameters are bounded by derivable
   traits at most. Private fields guard the invariants of their struct, even
   within its crate, but the literal of a non-exhaustive struct is only built
   outside its crate with [only_public]. *)
let literals () =
  let only_public = (Config.get ()).only_public in
  let non_exhaustive : Meta.attribute -> bool = function
    | AttrBuiltin (RustcAttributeKindNonExhaustive _) -> true
    | _ -> false
  in
  let has_ref ty = List.exists [%matches? Types.TRef _] (Types.parts ty) in
  Types.TypeDeclId.Map.bindings (Crate.get_crate ()).type_decls
  |> List.filter_map
       (fun (id, ({ item_meta; generics; kind; _ } : Types.type_decl)) ->
         match kind with
         | Struct fields
           when item_meta.is_local
                && (item_meta.attr_info.exported || not only_public)
                && List.for_all
                     (fun (f : Types.field) -> f.attr_info.public)
                     fields
                && (not
                      (only_public
                      && List.exists non_exhaustive
                           item_meta.attr_info.attributes))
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
             if List.exists has_ref (Crate.as_struct_tys adt) then None
             else Some adt
         | _ -> None)

module Impls = Stdlib.Map.Make (struct
  type t = Types.TraitImplId.id list

  let compare = List.compare Types.TraitImplId.compare_id
end)

(* The types [MaybeUninit<T>] among [tys] *)
let maybe_uninits tys =
  List.filter_map
    (function
      | Types.TAdt ({ builtin = None; _ } as adt)
        when Drop.adt_lang_item adt = Some RustcLangItemMaybeUninit ->
          Some adt
      | _ -> None)
    tys
  |> List.sort_uniq Types.compare_type_decl_ref

(* The constructors of the types [MaybeUninit<T>] [adts]: [new(t)] only when [T]
   needs no drop, as the union never drops [t], which the client would leak *)
let maybe_uninit_ctors drops adts =
  ListLabels.concat_map adts ~f:(fun (adt : Types.type_decl_ref) ->
      Wrapper.maybe_uninit `Uninit adt
      ::
      (if
         List.for_all
           (fun ty -> Drop.needs_drop drops ty = No)
           adt.generics.types
       then [ Wrapper.maybe_uninit `New adt ]
       else []))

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

(* The library of the functions without instances and of the struct literals,
   and a library for each instance of the functions with unsafe-trait bounds,
   with its name *)
let get () : t * (string * t) list =
  let crate = Crate.get_crate () in
  let instances =
    Types.FunDeclId.Map.bindings crate.fun_decls
    |> List.filter (fun (_, f) -> (not (Drop.is_drop f)) && can_infer f)
    |> List.concat_map (fun (_, f) -> Bounds.instances f)
  in
  (* The types that the wrappers of [ops] may drop or read: those of the
     signatures and their parts. The components of tuples and boxes are dropped
     separately when they are split, and the pointees of the references within
     them are dropped from their places. *)
  let tys_of ops =
    ListLabels.concat_map ops ~f:(fun (_, op) ->
        let inputs, output = Wrapper.signature op in
        List.concat_map Types.parts (output :: inputs))
  in
  (* The functions run before the literals and the constructors of [MaybeUninit]
     in a pass: [by_impls] reverses them *)
  let ops =
    List.map (fun adt -> ([], Wrapper.literal adt)) (literals ())
    @ List.map (fun (impls, f) -> (impls, Wrapper.of_fun f)) instances
  in
  let tys = tys_of ops in
  let maybe_uninits = maybe_uninits tys in
  let tys =
    tys
    @ List.concat_map
        (fun (adt : Types.type_decl_ref) ->
          List.concat_map Types.parts adt.generics.types)
        maybe_uninits
  in
  let drops = Drop.get tys in
  let ops =
    List.map (fun op -> ([], op)) (maybe_uninit_ctors drops maybe_uninits) @ ops
  in
  let library = of_ops (Wrapper.make drops (Copy.get tys)) in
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

let start = { summ_ctx = Summary.Context.empty; seen = empty; unseen = empty }

(* Stage the summaries of [wrappers] on the inputs with an unvisited summary *)
let stage_summaries ~fuel ~on_bugs summ_ctx wrappers =
  (* Infer summaries and prune summary context *)
  Monad.ResultM.fold_list wrappers ~init:summ_ctx
    ~f:(fun summ_ctx (wrapper, tys) ->
      let+ summ_ctx =
        let@ () =
          L.with_section
            (Fmt.str "Inferring summary for %a" Crate.pp_name
               (Wrapper.name wrapper))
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
