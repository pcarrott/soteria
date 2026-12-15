open Soteria.Soteria_std
open Syntaxes.FunctionWrap

(* The size of the OCaml heap, in bytes *)
let heap () = (Gc.quick_stat ()).heap_words * (Sys.word_size / 8)

(* Runs [f] within [time] seconds and [memory] MiB of growth of the OCaml heap,
   after emptying the caches: once either is spent, symbolic execution stops at
   its next step or solver check, and [spent ()] tells which one ran out *)
let run ~time ~memory f =
  Soteria.Symex.Caches.clear ();
  Gc.full_major ();
  let deadline = Unix.gettimeofday () +. float_of_int time in
  let initial_heap = heap () in
  let out_of_memory () = heap () - initial_heap > memory lsl 20 in
  let spent () =
    if out_of_memory () then Some "memory"
    else if Unix.gettimeofday () > deadline then Some "time"
    else None
  in
  let alarm =
    Gc.create_alarm (fun () ->
        if out_of_memory () then Soteria.Symex.Fuel_gauge.exhaust ())
  in
  let@ () = Fun.protect ~finally:(fun () -> Gc.delete_alarm alarm) in
  let@ () = Soteria.Symex.Fuel_gauge.with_deadline deadline in
  f spent
