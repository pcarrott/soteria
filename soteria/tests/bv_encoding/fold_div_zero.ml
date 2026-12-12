(* Folding a division by zero must agree with its encoding *)

open Soteria.Bv_values
module Typed = Typed.Make (Svalue.Dummy_ext) ()
open Svalue
open Typed.Svalue
module Z3 = Soteria.Solvers.Z3.Make (Encoding.Make (Typed))

let solver = Z3.init ()
let size = 8
let ty = TBitVector size

let agrees_with_encoding (op : Binop.t) fold () =
  for c = 0 to (1 lsl size) - 1 do
    let c = BitVec.mk size (Z.of_int c) in
    let zero = BitVec.zero size in
    let folded = fold c zero in
    Z3.reset solver;
    let encoded = Binop (op, c, zero) <| ty in
    Z3.add_constraint solver
      (Unop (Not, Binop (Eq, encoded, folded) <| TBool) <| TBool);
    match Z3.check_sat solver with
    | Unsat -> ()
    | Sat -> Alcotest.failf "%a differs from its encoding" pp encoded
    | Unknown -> Alcotest.fail "unknown"
  done

let () =
  Alcotest.run "fold_div_zero"
    [
      ( "div_zero",
        [
          Alcotest.test_case "c /u 0" `Quick
            (agrees_with_encoding (Div false) (BitVec.div ~signed:false));
          Alcotest.test_case "c /s 0" `Quick
            (agrees_with_encoding (Div true) (BitVec.div ~signed:true));
          Alcotest.test_case "c %u 0" `Quick
            (agrees_with_encoding (Rem false) (BitVec.rem ~signed:false));
          Alcotest.test_case "c %s 0" `Quick
            (agrees_with_encoding (Rem true) (BitVec.rem ~signed:true));
        ] );
    ]
