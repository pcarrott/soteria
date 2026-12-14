(* Learning from an operation with a known operand *)

open Soteria.Bv_values
module Typed = Typed.Make (Svalue.Dummy_ext) ()
open Svalue
open Typed.Svalue
module Subst = Typed.Expr.Subst

let ty = TBitVector 8
let var i = mk_var (Soteria.Symex.Var.of_int i) ty

(* The syntactic variables [x] and [c], where [c] is known as [k] *)
let x, c, k, a = (var 0, var 1, var 10, var 11)
let known = Option.get (Subst.learn Subst.empty c (Typed.type_ k))

let learns e expected () =
  match Subst.learn known e (Typed.type_ a) with
  | None -> Alcotest.failf "nothing learned from %a := %a" pp e pp a
  | Some s ->
      let x', _ =
        Subst.apply ~missing_var:(fun _ _ -> Alcotest.fail "x not learned") s x
      in
      Alcotest.(check string)
        "x"
        (Fmt.to_to_string pp expected)
        (Fmt.to_to_string Typed.ppa x')

let () =
  Alcotest.run "learn_known"
    [
      ( "learn_known",
        [
          Alcotest.test_case "x + c := a" `Quick
            (learns (BitVec.add x c) (BitVec.sub a k));
          Alcotest.test_case "c + x := a" `Quick
            (learns (BitVec.add c x) (BitVec.sub a k));
          Alcotest.test_case "x - c := a" `Quick
            (learns (BitVec.sub x c) (BitVec.add a k));
          Alcotest.test_case "c - x := a" `Quick
            (learns (BitVec.sub c x) (BitVec.sub k a));
          Alcotest.test_case "x ^ c := a" `Quick
            (learns (BitVec.xor x c) (BitVec.xor a k));
          Alcotest.test_case "c ^ x := a" `Quick
            (learns (BitVec.xor c x) (BitVec.xor a k));
        ] );
    ]
