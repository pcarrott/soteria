(* Folding a shift by an amount past the width must agree with its encoding,
   even when the amount does not fit in an OCaml int *)

open Soteria.Bv_values
module Typed = Typed.Make (Svalue.Dummy_ext) ()
open Svalue
open Typed.Svalue
module Z3 = Soteria.Solvers.Z3.Make (Encoding.Make (Typed))

let solver = Z3.init ()
let width = 64
let ty = TBitVector width
let values = [ Z.zero; Z.one; Z.of_int 0x1234; Z.(pred (shift_left one width)) ]

let amounts =
  [
    Z.of_int width;
    Z.(shift_left one 62);
    Z.(shift_left one 63);
    Z.(pred (shift_left one width));
  ]

let agrees_with_encoding (op : Binop.t) fold () =
  List.iter
    (fun c ->
      List.iter
        (fun s ->
          let c = BitVec.mk_masked width c in
          let s = BitVec.mk_masked width s in
          let folded = fold c s in
          Z3.reset solver;
          let encoded = Binop (op, c, s) <| ty in
          Z3.add_constraint solver
            (Unop (Not, Binop (Eq, encoded, folded) <| TBool) <| TBool);
          match Z3.check_sat solver with
          | Unsat -> ()
          | Sat -> Alcotest.failf "%a differs from its encoding" pp encoded
          | Unknown -> Alcotest.fail "unknown")
        amounts)
    values

let () =
  Alcotest.run "fold_wide_shift"
    [
      ( "wide_shift",
        [
          Alcotest.test_case "c << s" `Quick
            (agrees_with_encoding Shl BitVec.shl);
          Alcotest.test_case "c >>u s" `Quick
            (agrees_with_encoding LShr BitVec.lshr);
          Alcotest.test_case "c >>s s" `Quick
            (agrees_with_encoding AShr BitVec.ashr);
        ] );
    ]
