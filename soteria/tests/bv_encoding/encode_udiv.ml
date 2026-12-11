(* Comparisons with an unsigned division are encoded without the division: the
   encoding must agree with the division, which [d = c /u y] encodes as is *)

open Soteria.Bv_values
module Typed = Typed.Make (Svalue.Dummy_ext) ()
open Svalue
open Typed.Svalue
module Z3 = Soteria.Solvers.Z3.Make (Encoding.Make (Typed))

let solver = Z3.init ()
let ty = TBitVector 8
let vars = List.init 4 (fun i -> (Soteria.Symex.Var.of_int i, ty))

let x, c, y, d =
  match List.map (fun (v, ty) -> mk_var v ty) vars with
  | [ x; c; y; d ] -> (x, c, y, d)
  | _ -> assert false

let agrees_with_division cmp () =
  Z3.reset solver;
  List.iter (fun (v, ty) -> Z3.declare_var solver v ty) vars;
  let div = Binop (Div false, c, y) <| ty in
  Z3.add_constraint solver (Binop (Eq, d, div) <| TBool);
  let same = Binop (Eq, cmp div, cmp d) <| TBool in
  Z3.add_constraint solver (Unop (Not, same) <| TBool);
  match Z3.check_sat solver with
  | Unsat -> ()
  | Sat -> Alcotest.fail "the encoding differs from the division"
  | Unknown -> Alcotest.fail "unknown"

let () =
  Alcotest.run "encode_udiv"
    [
      ( "udiv",
        [
          Alcotest.test_case "x <=u c /u y" `Quick
            (agrees_with_division (fun q -> Binop (Leq false, x, q) <| TBool));
          Alcotest.test_case "c /u y <u x" `Quick
            (agrees_with_division (fun q -> Binop (Lt false, q, x) <| TBool));
        ] );
    ]
