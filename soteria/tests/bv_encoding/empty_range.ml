(* The interval analysis encodes a range emptied by an unsatisfiable
   constraint *)

open Soteria.Bv_values
module Typed = Typed.Make (Svalue.Dummy_ext) ()
open Typed.Svalue
module Analyses = Analyses.Make (Typed)
module Interval = Analyses.Interval

let x = mk_var (Soteria.Symex.Var.of_int 0) (TBitVector 8)
let bv n = BitVec.mk 8 (Z.of_int n)

(* The range of [x] is [8, 254], and then [x < 7] empties it: its lower bound
   becomes 256, one past the largest 8-bit value *)
let test_encode () =
  let st = Interval.init () in
  let add v = ignore (Interval.add_constraint st v) in
  add (BitVec.leq ~signed:false (bv 8) x);
  add (BitVec.lt ~signed:false x (bv 255));
  add (Bool.not (BitVec.leq ~signed:false (bv 7) x));
  Alcotest.(check (list string))
    "encoding" [ "false" ]
    (List.map
       (fun v -> Fmt.to_to_string Typed.ppa v)
       (Iter.to_list (Interval.encode st)))

let () =
  Alcotest.run "empty_range"
    [
      ( "empty_range",
        [ Alcotest.test_case "an empty range is false" `Quick test_encode ] );
    ]
