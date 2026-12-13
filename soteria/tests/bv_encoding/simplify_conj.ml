(* Simplifying a conjunction with the variables it fixes to a constant *)

open Soteria.Bv_values
module Typed = Typed.Make (Svalue.Dummy_ext) ()
open Svalue
open Typed.Svalue

let ty = TBitVector 8
let var i = mk_var (Soteria.Symex.Var.of_int i) ty
let x, y, z = (var 0, var 1, var 2)
let one = BitVec.mk 8 Z.one
let le a b = BitVec.leq ~signed:false a b
let div a b = BitVec.div ~signed:false a b
let show atoms = Fmt.(to_to_string (Dump.list pp)) atoms

let simplifies_to atoms expected () =
  Alcotest.(check string)
    "conjunction" (show expected)
    (show (Typed.Expr.simplify_conj atoms))

let () =
  Alcotest.run "simplify_conj"
    [
      ( "simplify_conj",
        [
          Alcotest.test_case "a fixed variable is replaced after its equality"
            `Quick
            (simplifies_to
               [ le x (div z y); Bool.sem_eq x one ]
               [ le one (div z y); Bool.sem_eq x one ]);
          Alcotest.test_case "a variable is fixed through another one" `Quick
            (simplifies_to
               [ le x z; Bool.sem_eq x y; Bool.sem_eq y one ]
               [ le one z; Bool.sem_eq x one; Bool.sem_eq y one ]);
          Alcotest.test_case "an atom made true is dropped" `Quick
            (simplifies_to
               [ le x one; Bool.sem_eq x one ]
               [ Bool.sem_eq x one ]);
        ] );
    ]
