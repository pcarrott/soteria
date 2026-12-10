module Typed =
  Soteria.Bv_values.Typed.Make (Soteria.Bv_values.Svalue.Dummy_ext) ()

module Symex = Soteria.Symex.Make (Soteria.Bv_values.Bv_solver.Z3_solver (Typed))
open Symex
open Syntax
open Typed.Infix

let bv n = Typed.BitVec.mk 32 (Z.of_int n)
let check c = branch_on c ~then_:(fun () -> return ()) ~else_:vanish

(* The analyses absorb [x == y], which leaves only a checked [Dirty {x, y}] slot
   linking [x] to [y]. The last check must follow that link, even though it only
   reaches [x] through an older slot, to see that [y < 3]. *)
let infeasible =
  let* x = nondet (Typed.t_int 32) in
  let* y = nondet (Typed.t_int 32) in
  let* z = nondet (Typed.t_int 32) in
  let* () = check (y <@ bv 3) in
  let* () = check (z <@ x) in
  let* () = check (x ==@ y) in
  check (bv 4 <@ z)

let test_infeasible () =
  Alcotest.(check int) "paths" 0 (List.length (run ~mode:UX infeasible))

let () =
  Alcotest.run "Slice closure"
    [
      ( "dirty",
        [
          Alcotest.test_case "Linked through a checked Dirty slot" `Quick
            test_infeasible;
        ] );
    ]
