(** The context of summaries, [SummCtx] in the Lean formalisation: for each
    type, summaries that under-approximate its type space *)

open Charon
open Soteria_rust_lib

module M = Stdlib.Map.Make (struct
  type t = Types.ty

  let compare = Types.compare_ty
end)

exception TypeNotSupported

let type_not_supported (_ : Types.ty) = raise TypeNotSupported

(* Each custom type has separate lists for visited, unvisited and staged
   summaries *)
type value =
  | Client of Summary.t list
  | Custom of Summary.t list * Summary.t list * Summary.t list

type t = (Summary.t list * Summary.t list * Summary.t list) M.t

(* Client types have values that a client makes without the library or any
   summary: scalars, opaque values of type variables, whose type the client
   chooses, and thin raw pointers *)
let is_client_ty ty =
  match ty with
  | Types.(TScalar _ | TVar _) -> true
  | TRawPtr (pointee, _) -> not (Layout.is_dst pointee)
  | _ -> false

(* The values that a client makes of the client type [ty]: any value of a scalar
   or a type variable, but only null for a raw pointer, as a client cannot make
   one with the provenance of an allocation that it does not own; addresses
   without provenance are a possible extension *)
let client_values ty =
  match ty with Types.TRawPtr _ -> Summary.null ty | _ -> Summary.nondet ty

(* Adds the summary [summ] of type [ty] to [ctx], unless it implies an existing
   summary of [ty]: the existing summaries that it implies are removed. The
   summary is staged for the next pass, unless [staged] is false: then it counts
   for the current pass already. *)
let add ?(staged = true) ty summ (ctx : t) : t =
  let key = Types.canonical ty in
  let summ = Summary.rename_tvars (Types.to_canonical ty) summ in
  let exception SummaryAlreadyExists in
  let[@tail_mod_cons] rec filter i = function
    | [] -> []
    | x :: l ->
        if
          Summary.implies ~names:("this summary", Fmt.str "summary %d" i) summ x
        then raise SummaryAlreadyExists
          (* The new summary implies an existing summary: discard the new
             summary *)
        else if
          Summary.implies ~names:(Fmt.str "summary %d" i, "this summary") x summ
        then filter (i + 1) l
          (* An existing summary implies the new summary: discard the existing
             summary *)
        else x :: filter (i + 1) l
  in
  let insert (v, u, s) =
    if staged then (v, u, summ :: s) else (v, summ :: u, s)
  in
  let opt_insert = function
    | None -> Some (insert ([], [], []))
    | Some (v, u, s) as summs -> (
        try Some (insert (filter 0 v, filter 0 u, filter 0 s))
        with SummaryAlreadyExists -> summs)
  in
  M.update key opt_insert ctx

(* The summaries of [ctx] that specialise to the type [target] with the fewest
   pinned type variables, those of the most specific type that [target] is an
   instance of, with how they specialise *)
let most_specific target (ctx : t) =
  M.fold
    (fun general (visited, unvisited, _) best ->
      match (Specialise.pin ~general target, visited @ unvisited, best) with
      | Some pin, (_ :: _ as summs), Some ((best : Specialise.pin), _)
        when pin.remaining <= best.remaining ->
          Some (pin, summs)
      | Some pin, (_ :: _ as summs), None -> Some (pin, summs)
      | _ -> best)
    ctx None

(* Specialises summaries of [ctx] to the type [target], which has none. Its
   canonical form would not do: summaries hold the types that type variables are
   pinned to, whose trait references drops need. The specialised summaries count
   for the current pass already: they come from summaries that it counts. A type
   variable is pinned at a time: each round adds summaries of a type closer to
   [target], which the next round starts from. *)
let rec specialise_for target (ctx : t) : t =
  match most_specific target ctx with
  | None -> ctx
  | Some (pin, summs) ->
      (* A type that summaries do not support has no values to supply *)
      let supplied, ctx =
        match find pin.ty ctx with
        | Client summs, ctx -> (summs, ctx)
        | Custom (visited, unvisited, _), ctx -> (visited @ unvisited, ctx)
        | exception TypeNotSupported -> ([], ctx)
      in
      let specialised = Specialise.summaries pin summs supplied in
      if List.is_empty specialised then ctx
      else
        let ctx =
          ListLabels.fold_left specialised ~init:ctx ~f:(fun ctx summ ->
              add ~staged:false pin.specialised summ ctx)
        in
        (* The last pinned type variable gives [target] *)
        if pin.remaining = 1 then ctx else specialise_for target ctx

(** The summaries of [ty], instantiated to its type variables. A custom type
    that has no summaries yet gets specialised ones, which are added to the
    context. *)
and find ty (ctx : t) : value * t =
  match ty with
  | Types.TAdt _ ->
      let key = Types.canonical ty in
      let ctx = if M.mem key ctx then ctx else specialise_for ty ctx in
      let v, u, s = Option.value ~default:([], [], []) (M.find_opt key ctx) in
      let inst = List.map (Summary.rename_tvars (Types.of_canonical ty)) in
      (Custom (inst v, inst u, inst s), ctx)
  | ty when is_client_ty ty -> (Client (client_values ty), ctx)
  | ty -> type_not_supported ty

(* The combinations of summaries for the types [tys] that use at least one
   unvisited summary, along with the context that holds the specialised
   summaries they need *)
let iter_summs tys (ctx : t) =
  let rec aux f ?(visited = false) ?(curr = []) ?(acc = []) = function
    | [] ->
        let acc = if visited then acc else curr :: acc in
        List.iter (fun summs -> Iter.of_list_product summs f) acc
    | Client summs :: values -> aux f values ~curr:(summs :: curr) ~acc
    | Custom (visited, unvisited, _) :: values ->
        let summs =
          ListLabels.fold_left values ~init:(unvisited :: curr)
            ~f:(fun acc -> function
            | Client summs -> summs :: acc
            | Custom (visited, unvisited, _) -> (visited @ unvisited) :: acc)
        in
        aux f values ~visited:true ~curr:(visited :: curr) ~acc:(summs :: acc)
  in
  try
    let ctx, values =
      ListLabels.fold_left_map tys ~init:ctx ~f:(fun ctx ty ->
          let value, ctx = find ty ctx in
          (ctx, value))
    in
    (ctx, fun f -> aux f (List.rev values))
  with TypeNotSupported -> (ctx, fun _ -> ())

(* Stages the summary [summ] of type [ty] for the next pass, if [ty] is a custom
   type. A client builds values of the other types, like tuples and boxes, from
   any values of their parts, whose summaries are kept instead. *)
let stage ty summ (ctx : t) : t =
  if Types.is_custom_adt ty then add ty summ ctx else ctx

let commit (ctx : t) : t = M.map (fun (v, u, s) -> (u @ v, s, [])) ctx

(* The context that holds the summaries of the generic instances of the trusted
   types that the crate declares; their instances at concrete types are left to
   specialisation *)
let init () : t =
  let instance (id, ({ item_meta; generics; _ } : Types.type_decl)) =
    Option.bind
      (fun item -> List.assoc_opt item Summary.trusted)
      item_meta.lang_item
    |> Option.map (fun summaries ->
        let generics = TypesUtils.generic_args_of_params () generics in
        let adt : Types.type_decl_ref = { id; generics; builtin = None } in
        (Types.TAdt adt, summaries adt))
  in
  Types.TypeDeclId.Map.bindings (Crate.get_crate ()).type_decls
  |> List.filter_map instance
  |> ListLabels.fold_left ~init:M.empty ~f:(fun ctx (ty, summs) ->
      ListLabels.fold_left summs ~init:ctx ~f:(fun ctx summ ->
          stage ty summ ctx))
  |> commit

(* The context with every committed summary visited, or every committed summary
   unvisited; staged summaries stay staged *)
let visit_all (ctx : t) : t = M.map (fun (v, u, s) -> (u @ v, [], s)) ctx
let unvisit_all (ctx : t) : t = M.map (fun (v, u, s) -> ([], u @ v, s)) ctx

let pp_summs kind fmt = function
  | [] -> Fmt.pf fmt "%s: none" kind
  | summs ->
      Fmt.pf fmt "@[<v 2>%s:@ %a@]" kind
        (Fmt.list ~sep:Fmt.cut Summary.pp)
        summs

let pp fmt (ctx : t) =
  let pp_entry fmt (key, (visited, unvisited, staged)) =
    Fmt.pf fmt "@[<v 2>%a:@ %a@ %a@ %a@]"
      (Crate.mk_pp PrintFmt.pp_ty)
      key (pp_summs "visited") visited (pp_summs "unvisited") unvisited
      (pp_summs "staged") staged
  in
  Fmt.pf fmt "@[<v>%a@]" (Fmt.list ~sep:Fmt.cut pp_entry) (M.bindings ctx)
