module Typed =
  Soteria.Bv_values.Typed.Make (Soteria.Bv_values.Svalue.Dummy_ext) ()

module Symex = Soteria.Symex.Make (Soteria.Bv_values.Bv_solver.Z3_solver (Typed))
open Symex
open Syntax
open Typed.Infix

let bv n = Typed.BitVec.mk 32 (Z.of_int n)

(* [assume] does not check the path condition: the steps after contradictory
   assumptions run until the path condition is checked *)
let steps_after ~check =
  let steps = ref 0 in
  let process =
    let* x = nondet (Typed.t_int 32) in
    let* y = nondet (Typed.t_int 32) in
    let* () = assume [ bv 1 <=@ x ] in
    let* () = assume [ y ==@ bv 0 ] in
    let* () = assume [ x ==@ y ] in
    let* () = if check then check_feasible () else return () in
    incr steps;
    return ()
  in
  let paths = List.length (run ~mode:UX process) in
  (!steps, paths)

let test_unchecked () =
  Alcotest.(check (pair int int))
    "steps, paths" (1, 0) (steps_after ~check:false)

let test_checked () =
  Alcotest.(check (pair int int))
    "steps, paths" (0, 0) (steps_after ~check:true)

let () =
  Alcotest.run "Check feasible"
    [
      ( "check_feasible",
        [
          Alcotest.test_case "Without a check, the path goes on" `Quick
            test_unchecked;
          Alcotest.test_case "A check drops the path" `Quick test_checked;
        ] );
    ]
