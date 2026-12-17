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

(* A tuple has no summaries of its own: a client can build one from any values
   of its components, and move its components out of it, so it is split into its
   components, whose summaries are kept instead *)
let ( let@ ) (ty, default) f = if Types.is_custom_adt ty then f () else default

let find ty (ctx : t) : value =
  match ty with
  | Types.TAdt _ ->
      let key = Types.canonical ty in
      let visited, unvisited, staged =
        Option.value ~default:([], [], []) (M.find_opt key ctx)
      in
      let inst = List.map (Summary.rename_tvars (Types.of_canonical ty)) in
      Custom (inst visited, inst unvisited, inst staged)
  | ty when is_client_ty ty -> Client (client_values ty)
  | ty -> type_not_supported ty

let iter_summs tys (ctx : t) f =
  let rec aux ?(visited = false) ?(curr = []) ?(acc = []) = function
    | [] ->
        let acc = if visited then acc else curr :: acc in
        let rec aux' ?(acc = []) = function
          | [] -> f (List.rev acc)
          | summs :: rest ->
              List.iter (fun s -> aux' ~acc:(s :: acc) rest) summs
        in
        List.iter aux' acc
    | Client summs :: values -> aux values ~curr:(summs :: curr) ~acc
    | Custom (visited, unvisited, _) :: values ->
        let summs =
          ListLabels.fold_left values ~init:(unvisited :: curr)
            ~f:(fun acc -> function
            | Client summs -> summs :: acc
            | Custom (visited, unvisited, _) -> (visited @ unvisited) :: acc)
        in
        aux values ~visited:true ~curr:(visited :: curr) ~acc:(summs :: acc)
  in
  try aux (List.rev_map (fun ty -> find ty ctx) tys)
  with TypeNotSupported -> ()

let stage ty summ (ctx : t) : t =
  let@ () = (ty, ctx) in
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
  let opt_cons = function
    | None -> Some ([], [], [ summ ])
    | Some (visited, unvisited, staged) as summs -> (
        try Some (filter 0 visited, filter 0 unvisited, summ :: filter 0 staged)
        with SummaryAlreadyExists -> summs)
  in
  M.update key opt_cons ctx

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
