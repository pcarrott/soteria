open Charon

type t

val name : t -> Types.name
val make : Drop.t -> Copy.t -> UllbcAst.fun_decl -> (t * Types.ty list) option

val exec :
  fuel:Soteria.Symex.Fuel_gauge.t ->
  t ->
  Summary.t list ->
  ( (Types.ty * Summary.t) list,
    [> `MemoryLeak of Witness.program | `TypeUnsound of Witness.program ] )
  result
