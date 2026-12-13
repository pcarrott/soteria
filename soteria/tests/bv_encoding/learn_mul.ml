(* Learning from a product with a known factor *)

open Soteria.Bv_values
module Typed = Typed.Make (Svalue.Dummy_ext) ()
open Svalue
open Typed.Svalue
module Subst = Typed.Expr.Subst

let ty = TBitVector 8
let var i = mk_var (Soteria.Symex.Var.of_int i) ty
let mul x y = BitVec.mul ~checked:checked_unsigned x y

(* The syntactic variables [x] and [c], where [c] is known as [k] *)
let x, c, k = (var 0, var 1, var 10)
let known = Option.get (Subst.learn Subst.empty c (Typed.type_ k))

let learns_factor (e, v) () =
  match Subst.learn known e (Typed.type_ v) with
  | None -> Alcotest.failf "nothing learned from %a := %a" pp e pp v
  | Some s ->
      let x', _ =
        Subst.apply ~missing_var:(fun _ _ -> Alcotest.fail "x not learned") s x
      in
      Alcotest.(check string) "x" "V|11|" (Fmt.to_to_string Typed.ppa x')

let learns_nothing (e, v) () =
  if Option.is_some (Subst.learn known e (Typed.type_ v)) then
    Alcotest.failf "learned from %a := %a" pp e pp v

let () =
  Alcotest.run "learn_mul"
    [
      ( "learn_mul",
        [
          Alcotest.test_case "x * c := a * k" `Quick
            (learns_factor (mul x c, mul (var 11) k));
          Alcotest.test_case "c * x := k * a" `Quick
            (learns_factor (mul c x, mul k (var 11)));
          Alcotest.test_case "x * c := a * m" `Quick
            (learns_nothing (mul x c, mul (var 11) (var 12)));
        ] );
    ]
