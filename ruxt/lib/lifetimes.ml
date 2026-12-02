open Charon
open Soteria_rust_lib
module RSet = Types.RegionId.Set

(* The lifetimes of a signature that we can track: [Var] is a lifetime parameter
   of the function. Lifetimes other than these and ['static] are [Unknown]. *)
type node = Static | Var of Types.region_id | Unknown

let node : Types.region -> node = function
  | RStatic -> Static
  | RVar (Free id) -> Var id
  | RVar (Bound _) | RBody _ | RErased -> Unknown

(* A set of lifetimes, where [All] contains every lifetime *)
type set = All | Vars of RSet.t

(* The lifetimes that a type mentions, besides those bound within it *)
let regions (ty : Types.ty) =
  let acc = ref [] in
  let visitor =
    object
      inherit [_] Types.iter_ty

      method! visit_region _ r =
        match r with RVar (Bound _) -> () | r -> acc := r :: !acc
    end
  in
  visitor#visit_ty () ty;
  !acc

(* The outlives relations [(long, short)] implied by the well-formedness of
   [ty]: the lifetimes in the pointee of a reference outlive the reference, and
   the lifetimes in an ADT other than a tuple or a box, or in a trait object,
   are conservatively assumed to outlive each other *)
let implied (ty : Types.ty) =
  let acc = ref [] in
  let visitor =
    object
      inherit [_] Types.iter_ty as super

      method! visit_ty env ty =
        (match ty with
        | TRef (r, pointee, _) ->
            List.iter (fun r' -> acc := (r', r) :: !acc) (regions pointee)
        | TAdt { builtin = Some (TTuple | TBox); _ } -> ()
        | TAdt _ | TDynTrait _ ->
            let rs = regions ty in
            List.iter
              (fun r -> List.iter (fun r' -> acc := (r, r') :: !acc) rs)
              rs
        | _ -> ());
        super#visit_ty env ty
    end
  in
  visitor#visit_ty () ty;
  !acc

(* The outlives relations declared by the where clauses of [fun_decl], with its
   lifetime parameters free, like in its entry signature *)
let declared (fun_decl : UllbcAst.fun_decl) =
  let open Substitute in
  let subst =
    subst_at_binder_zero
    @@ make_sb_subst_from_generics fun_decl.generics
         (Common.Charon_util.entry_generics fun_decl)
         Self
  in
  let generics =
    st_substitute_visitor#visit_generic_params subst fun_decl.generics
  in
  List.map
    (fun (b : _ Types.region_binder) -> b.binder_value)
    generics.regions_outlive

(* The lifetimes and the pointee types of the references in a value of type
   [ty], including those within tuples, boxes and pointees, which each point to
   a place of their own *)
let rec ref_places (ty : Types.ty) =
  match (Types.components ty, ty) with
  | Some tys, _ -> List.concat_map ref_places tys
  | None, TRef (r, pointee, _) -> ref_places pointee @ [ (r, pointee) ]
  | None, _ -> []

type t = {
  (* The lifetimes outlived by a lifetime of the signature, including itself *)
  outlived : Types.region -> set;
  (* The lifetimes outlived by the lifetime of some reference argument, or of a
     reference written behind a mutable reference output: a value whose type
     mentions none of them cannot borrow from the arguments *)
  borrowed : set;
}

let mentions (set : set) (regions : Types.region list) =
  match set with
  | Vars s when RSet.is_empty s -> false
  | _ ->
      List.exists
        (fun r ->
          match (node r, set) with
          | _, All | Unknown, _ -> true
          | Static, Vars _ -> false
          | Var id, Vars s -> RSet.mem id s)
        regions

let union sets =
  List.fold_left
    (fun acc set ->
      match (acc, set) with
      | All, _ | _, All -> All
      | Vars a, Vars b -> Vars (RSet.union a b))
    (Vars RSet.empty) sets

(* Whether a value of type [ty] may borrow from the place of a reference with
   lifetime [r] *)
let borrows_from { outlived; _ } ty r = mentions (outlived r) (regions ty)

(* Whether the value of type [ty] in the place of a reference with lifetime [r]
   may borrow from itself: a safe client can then neither use it after the call
   nor move it *)
let self_borrows lifetimes r ty = borrows_from lifetimes ty r

(* Whether dropping a value of type [ty] may use the lifetimes of [set], which
   dropck forbids when they may dangle: when it runs a [Drop] impl of a type
   that mentions them in arguments that the impl does not mark [#[may_dangle]],
   or a drop that cannot be seen. The impl may still drop values of the type
   arguments that it marks, so their drop must not use them either. *)
let rec drop_uses ?(seen = []) (drops : Drop.t) set (ty : Types.ty) =
  let aux = drop_uses ~seen:(ty :: seen) drops set in
  match Drop.needs_drop drops ty with
  (* A type argument may not be a type whose drop was computed *)
  | _ when [%matches? Types.TRef _ | TRawPtr _] ty -> false
  | No -> false
  | Unknown -> true
  | Yes when List.exists (Types.equal_ty ty) seen -> false
  | Yes -> (
      match ty with
      | TAdt { builtin = Some TTuple; generics = { types; _ }; _ } ->
          List.exists aux types
      | TAdt { builtin = Some TBox; generics = { types; _ }; _ } ->
          aux (List.hd types)
      | TAdt adt ->
          (match Types.TypeDeclId.Map.find_opt adt.id drops.impls with
            | None -> false
            | Some { dangling; _ } ->
                let kept_regions, kept_tys, marked_tys =
                  TraitImpl.split_dangling dangling adt.generics
                in
                mentions set (kept_regions @ List.concat_map regions kept_tys)
                || List.exists
                     (fun ty -> mentions set (regions ty) && aux ty)
                     marked_tys)
          || List.exists aux (Drop.adt_field_tys adt)
      | TArray (ty, _, _) -> aux ty
      (* Type variables stand for types without lifetimes *)
      | TVar _ -> false
      | _ -> true)

(* Whether the witness may keep a value of type [ty], or a part of it, until its
   end, as its drop cannot be run *)
let rec may_keep drops (ty : Types.ty) =
  Drop.needs_drop drops ty = Unknown
  ||
  match (Types.components ty, ty) with
  | Some tys, _ -> List.exists (may_keep drops) tys
  | None, TRef (_, pointee, _) -> may_keep drops pointee
  | None, _ -> false

(* Orders the places behind the reference arguments, each given with the
   lifetime of its reference and its type, so that a place is dropped before the
   places it may borrow from. Otherwise, the places are dropped in the reverse
   order of the arguments. Such an order always exists: a place borrows from
   another only when the lifetime of the other's reference outlives its own, so
   places that borrow from each other also borrow from themselves. *)
let drop_order lifetimes places =
  let borrows_from (_, ty, _) (r, _, _) = borrows_from lifetimes ty r in
  (* The places that may borrow from themselves are never used after the call:
     they do not constrain the order of the others, and are dropped last *)
  let self_borrowed, places =
    List.partition (fun p -> borrows_from p p) places
  in
  let rec aux acc = function
    | [] -> List.rev acc
    | places ->
        let others p = List.filter (fun p' -> p' != p) places in
        let p =
          List.find
            (fun p ->
              not (List.exists (fun p' -> borrows_from p' p) (others p)))
            places
        in
        aux (p :: acc) (others p)
  in
  aux [] (List.rev places) @ self_borrowed

(* There is no [t] when a safe client cannot drop the values behind the
   reference arguments. A value that borrows from itself and needs drop is
   dropped at the end of a block around the call, after the places it may borrow
   from: its drop must not use the lifetimes of the reference arguments, and the
   values that the witness keeps beyond the block must not borrow from it. When
   the function outputs a mutable reference, the values written behind it are
   bound after the call, so those that borrow from themselves cannot be moved
   into the block. *)
let make drops (fun_decl : UllbcAst.fun_decl) : t option =
  let Types.{ inputs; output; _ } = fun_decl.signature in
  let edges =
    declared fun_decl @ List.concat_map implied (output :: inputs)
    |> List.map (fun (long, short) -> (node long, node short))
  in
  let precise =
    List.for_all (fun (l, s) -> l <> Unknown && s <> Unknown) edges
  in
  (* The lifetimes outlived by [r], including itself *)
  let closure r =
    let rec aux seen = function
      | [] -> Vars seen
      | Static :: _ | Unknown :: _ -> All
      | Var id :: todo when RSet.mem id seen -> aux seen todo
      | (Var id as n) :: todo ->
          let next =
            List.filter_map (fun (l, s) -> if l = n then Some s else None) edges
          in
          aux (RSet.add id seen) (next @ todo)
    in
    if precise then aux RSet.empty [ node r ] else All
  in
  let arg_places = List.concat_map ref_places inputs in
  let written_places =
    match output with TRef (_, ty, RMut) -> ref_places ty | _ -> []
  in
  let places = arg_places @ written_places in
  let borrowed = union (List.map (fun (r, _) -> closure r) places) in
  let lifetimes = { outlived = closure; borrowed } in
  let is_scoped (r, ty) =
    self_borrows lifetimes r ty && Drop.needs_drop drops ty <> Drop.No
  in
  let scoped, others = List.partition is_scoped places in
  let droppable =
    (not (List.exists is_scoped written_places))
    && List.for_all (fun (_, ty) -> not (drop_uses drops borrowed ty)) scoped
  in
  let kept_outside =
    let scoped_set = union (List.map (fun (r, _) -> closure r) scoped) in
    List.exists
      (fun ty -> mentions scoped_set (regions ty) && may_keep drops ty)
      (output :: List.map snd others)
  in
  if droppable && not kept_outside then Some lifetimes else None

(* Whether a value of type [ty] may borrow from the reference arguments *)
let borrows { borrowed; _ } ty = mentions borrowed (regions ty)
