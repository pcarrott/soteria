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

let is_constructor fun_ref =
  let Types.{ inputs; _ } = Bounds.signature fun_ref in
  List.for_all Summary.Context.is_base_ty (List.concat_map Types.leaves inputs)

module Impls = Stdlib.Map.Make (struct
  type t = Types.TraitImplId.id list

  let compare = List.compare Types.TraitImplId.compare_id
end)

(* The library of the functions [instances] *)
let of_instances wrap instances =
  let constructors, fun_decls = List.partition is_constructor instances in
  {
    constructors = List.map wrap constructors;
    fun_decls = List.map wrap fun_decls;
  }

(* The name of an instance: the impls that it uses *)
let instance_name impls =
  let name id = (Crate.get_trait_impl_raw id).item_meta.name in
  String.concat ", "
    (List.map (fun id -> Fmt.str "%a" Crate.pp_name (name id)) impls)

(* The library of the functions without instances, and a library for each
   instance of the functions with unsafe-trait bounds, with its name *)
let get () : t * (string * t) list =
  let crate = Crate.get_crate () in
  let instances =
    Types.FunDeclId.Map.bindings crate.fun_decls
    |> List.filter (fun (_, f) -> (not (Drop.is_drop f)) && can_infer f)
    |> List.concat_map (fun (_, f) -> Bounds.instances f)
  in
  (* The types that the wrappers may drop or read: those of the signatures and
     their parts. The components of tuples and boxes are dropped separately when
     they are split, and the pointees of the references within them are dropped
     from their places. *)
  let tys =
    List.concat_map
      (fun (_, fun_ref) ->
        let Types.{ inputs; output; _ } = Bounds.signature fun_ref in
        List.concat_map Types.parts (output :: inputs))
      instances
  in
  let library = of_instances (Wrapper.make (Drop.get tys) (Copy.get tys)) in
  (* The instances of the functions, by the impls that they use *)
  let by_impls =
    List.fold_left
      (fun by_impls (impls, i) -> Impls.add_to_list impls i by_impls)
      Impls.empty instances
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
