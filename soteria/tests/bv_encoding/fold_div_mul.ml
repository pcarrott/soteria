(* Folding the division of an exact product by one of its factors must agree
   with the division, which the encoding keeps as is *)

open Soteria.Bv_values
module Typed = Typed.Make (Svalue.Dummy_ext) ()
open Svalue
open Typed.Svalue
module Z3 = Soteria.Solvers.Z3.Make (Encoding.Make (Typed))

let solver = Z3.init ()
let ty = TBitVector 8
let vars = List.init 2 (fun i -> (Soteria.Symex.Var.of_int i, ty))

let x, y =
  match List.map (fun (v, ty) -> mk_var v ty) vars with
  | [ x; y ] -> (x, y)
  | _ -> assert false

let agrees_with_division (l, r) () =
  let product = Binop (Mul checked_unsigned, l, r) <| ty in
  let folded = BitVec.div ~signed:false product y in
  (match folded.node.kind with
  | Binop (Div _, _, _) -> Alcotest.failf "%a is not folded" pp folded
  | _ -> ());
  Z3.reset solver;
  List.iter (fun (v, ty) -> Z3.declare_var solver v ty) vars;
  (* The product is exact *)
  Z3.add_constraint solver
    (Unop (Not, Binop (MulOvf false, x, y) <| TBool) <| TBool);
  let division = Binop (Div false, product, y) <| ty in
  Z3.add_constraint solver
    (Unop (Not, Binop (Eq, division, folded) <| TBool) <| TBool);
  match Z3.check_sat solver with
  | Unsat -> ()
  | Sat -> Alcotest.failf "%a differs from the division" pp folded
  | Unknown -> Alcotest.fail "unknown"

let () =
  Alcotest.run "fold_div_mul"
    [
      ( "div_mul",
        [
          Alcotest.test_case "(x *cku y) /u y" `Quick
            (agrees_with_division (x, y));
          Alcotest.test_case "(y *cku x) /u y" `Quick
            (agrees_with_division (y, x));
        ] );
    ]
