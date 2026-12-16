module Config_ = Config
open Soteria_rust_lib
module Config = Config_
open Result.Syntax
open Soteria.Terminal.Diagnostic
open Syntaxes.FunctionWrap
open Analyses.Util

(* The instances whose analysis ran out of time or memory *)
let instances_out_of_budget = "ruxt.instances-out-of-budget"

let exec_crate ~on_bug (crate : Crate.t) =
  let@ () = Crate.with_crate crate in
  let@ () = Call_graph.with_dumped () in
  let config = Config.get () in
  (* Set fuel for summary inference *)
  let fuel =
    let open Soteria.Symex.Fuel_gauge in
    let fuel = function None -> Fuel_value.Infinite | Some i -> Finite i in
    { steps = Finite config.step_fuel; branching = fuel config.branch_fuel }
  in
  (* A call with bugs ends the analysis, unless every bug is reported *)
  let on_bugs bugs =
    List.iter on_bug bugs;
    if config.all_bugs || List.is_empty bugs then Ok () else Error `Bug
  in
  let analyse ~on_bugs =
    Library.analyse ~fuel ~on_bugs ~passes:config.pass_fuel
  in
  (* Each instance is analysed apart, within its budget: once it is spent, its
     analysis stops after the current call *)
  let analyse_instance base (name, library) =
    let time = config.instance_time and memory = config.instance_memory in
    let@ spent = Budget.run ~time ~memory in
    let on_bugs bugs =
      let* () = on_bugs bugs in
      match spent () with
      | Some resource -> Error (`Budget resource)
      | None -> Ok ()
    in
    match analyse ~on_bugs base library with
    | Ok _ -> Ok ()
    | Error `Bug -> Error `Bug
    | Error (`Budget resource) ->
        Soteria.Stats.As_ctx.push_str instances_out_of_budget
          (Fmt.str "%s: %s" name resource);
        Ok ()
  in
  (* Collect statistics from all the runs *)
  let _, stats =
    let@ () = Layout.Session.with_layout_cache in
    let@ () = Soteria.Stats.As_ctx.with_ () in
    let library, instances = Library.get () in
    let@ () = Soteria.Stats.As_ctx.add_time_of_to "ruxt.analysis_time" in
    (* Each instance is analysed apart, after the functions without instances,
       which do not depend on it *)
    let* base = analyse ~on_bugs (Library.start ()) library in
    Monad.ResultM.fold_list instances ~init:() ~f:(fun () instance ->
        analyse_instance base instance)
  in
  Soteria.Stats.output stats

let with_exn_and_config config f =
  try
    Config.set_and_lock_global config;
    let outcome = f () in
    Analyses.Outcome.exit outcome
  with
  | Frontend.FrontendError e -> fatal ~name:"Frontend" ~code:3 e
  | Frontend.CompilationError (info, msg) ->
      print_diagnostic_simple ~severity:Error "Compilation error";
      Fmt.pr "@.%s@.%a@.@." msg Unimplemented.pp
        (Unimplemented.make
           ~tip:
             ( "You can try cleaning plugins and rebuilding them",
               Some "soteria-rust build-plugins [compilation flags]" )
           ~issue:388
           ("Compilation failed while " ^ info));
      Analyses.Outcome.exit Error
  | Exn.Config_error err ->
      fatal ~name:"Config" ~code:Cmdliner.Cmd.Exit.cli_error err

let exec (crate : Crate.t) =
  (* Each bug is printed once it is found, so that a later crash or timeout does
     not lose it; only the first bug at each place is printed, counting leaks
     apart *)
  let found = ref [] in
  let on_bug bug =
    if not (List.exists (Wrapper.same_bug bug) !found) then (
      found := bug :: !found;
      Fmt.pr "%a@?" Wrapper.pp_bug bug)
  in
  exec_crate ~on_bug crate;
  let outcome =
    if List.is_empty !found then (
      Fmt.pr "No type unsoundness found!\n";
      Analyses.Outcome.Ok)
    else Analyses.Outcome.Error
  in
  Analyses.Outcome.exit outcome

let exec_ruxt config target =
  let@ () = with_exn_and_config config in
  let compile () = Frontend.parse_ullbc target in
  Driver.wrap_step "Compiling" compile |> exec
