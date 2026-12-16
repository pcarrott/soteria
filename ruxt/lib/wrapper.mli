open Charon

type t

val pp_name : t Fmt.t

(** An operation that a client runs: a function of the library, or one of the
    language *)
type op

(** The types of the arguments and of the output of an operation *)
val signature : op -> Types.ty list * Types.ty

(** A call of a function of the library *)
val of_fun : Types.fun_decl_ref -> op

(** The literal of a struct, whose fields hold no references *)
val literal : Types.type_decl_ref -> op

(** The read of a field, of a [Copy] type, of a struct through a shared
    reference *)
val getter : Types.type_decl_ref -> Types.field_id -> op

(** The assignment of a field of a struct through a mutable reference, whose old
    value is dropped in place *)
val setter : Types.type_decl_ref -> Types.field_id -> op

(** Wraps an operation, with the types of the summaries that it takes *)
val make : Drop.t -> Copy.t -> op -> t * Types.ty list

(** A bug found by a call, with its witness *)
type bug

(** Whether two bugs are the same: both leaks or neither, at the same place in
    the crate, or else in the same operation run *)
val same_bug : bug -> bug -> bool

(** What went wrong and where, and its witness *)
val pp_bug : bug Fmt.t

(** The summaries of a call, and the bugs found on its other paths *)
val exec :
  fuel:Soteria.Symex.Fuel_gauge.t ->
  t ->
  Summary.t list ->
  (Types.ty * Summary.t) list * bug list
