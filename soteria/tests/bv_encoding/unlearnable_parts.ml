(* The parts of a value that cannot be learned from a value of the same shape *)

open Soteria.Bv_values
module Typed = Typed.Make (Svalue.Dummy_ext) ()
open Svalue
open Typed.Svalue
module Subst = Typed.Expr.Subst

let ty = TBitVector 8
let var i = mk_var (Soteria.Symex.Var.of_int i) ty
let add x y = BitVec.add x y
let b2bv b = BitVec.of_bool 8 b
let k, b = (var 0, mk_var (Soteria.Symex.Var.of_int 1) TBool)

(* The variable [k] is known, as itself *)
let known = Option.get (Subst.learn Subst.empty k (Typed.type_ k))

let parts_are s e expected () =
  Alcotest.(check string)
    "parts"
    (Fmt.(to_to_string (Dump.list pp)) expected)
    (Fmt.(to_to_string (Dump.list pp)) (Typed.Expr.unlearnable_parts s e))

let () =
  Alcotest.run "unlearnable_parts"
    [
      ( "unlearnable_parts",
        [
          Alcotest.test_case "a known variable is not a placeholder" `Quick
            (parts_are known (add k (b2bv b)) [ add k (b2bv b) ]);
        ] );
    ]
