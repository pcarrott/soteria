open Charon

type t

val name : t -> Types.name
val make : Drop.t -> Copy.t -> UllbcAst.fun_decl -> (t * Types.ty list) option

(** A bug found by a call, with its witness *)
type bug

(** Whether two bugs are the same: both leaks or neither, at the same place in
    the crate, or else in the same function called *)
val same_bug : bug -> bug -> bool

(** What went wrong and where, and its witness *)
val pp_bug : bug Fmt.t

(** The summaries of a call, and the bugs found on its other paths *)
val exec :
  fuel:Soteria.Symex.Fuel_gauge.t ->
  t ->
  Summary.t list ->
  (Types.ty * Summary.t) list * bug list
