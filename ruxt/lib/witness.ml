open Charon
open Soteria_rust_lib

module Typed = struct
  include Svalue.Typed

  let rename_tvars f v = Expr.of_value (Adt.map_poly f (type_ v))
end

module Value = struct
  type t = Typed.T.any Typed.t
  type syn = Typed.Expr.t

  let pp fmt : t -> unit = Typed.pp Typed.T.pp_any fmt
  let pp_syn fmt : syn -> unit = Typed.Expr.pp fmt
  let to_syn : t -> syn = Typed.Expr.of_value
  let iter_vars (syn : syn) = Typed.Svalue.iter_vars syn
  let subst : (syn -> t) -> syn -> t = Typed.Expr.subst
  let of_ptr : [> Typed.T.sptr_f ] Typed.t -> t = Typed.as_any
  let as_ptr : t -> [< Typed.T.sptr_f ] Typed.t = Typed.cast_ptr_f

  (* Whether [v] mentions a value of the type variable [id] that lost its
     identity, as it is zero-sized *)
  let mentions_wildcard id (v : syn) =
    Typed.Adt.exists_poly (Types.TypeVarId.equal_id id) (Typed.type_ v)

  let learn_eq (syn : syn) (ret : t) = Rustsymex.Consumer.learn_eq syn ret
  let rename_tvars f : syn -> syn = Typed.rename_tvars f

  let nondet (ty : Types.ty) : t Rustsymex.t =
    let open Rustsymex.Syntax in
    let* res, _ =
      Layout.SM.run_with_state ~state:None (Value_codec.nondet_valid ty)
    in
    match res with
    | Soteria.Soteria_std.Compo_res.Ok ret -> Rustsymex.return ret
    | _ -> failwith "Expected Ok in nondet"

  (* Ties each maximal part of [v] that implications between summaries cannot
     learn to a fresh variable, where the variables of [learned] are learned
     before [v], and keeps the rest of [v], such as the locations of its
     blocks. *)
  let make_learnable ~learned (v : t) : t Rustsymex.t =
    let open Rustsymex.Syntax in
    let learned =
      let subst = Typed.Expr.Subst.empty in
      let learn_var subst (x, ty) =
        let var = Typed.mk_var x ty in
        Typed.(Expr.Subst.learn subst (Expr.of_value var) var) |> Option.get
      in
      Iter.(of_list learned >>= Typed.iter_vars |> fold learn_var subst)
    in
    let parts = Typed.Expr.unlearnable_parts learned (to_syn v) in
    if List.is_empty parts then Rustsymex.return v
    else
      let freshen part =
        let* var = Rustsymex.nondet (Typed.Expr.ty part) in
        let+ () = Rustsymex.assume [ Typed.sem_eq (Typed.type_ part) var ] in
        (part, Typed.untyped var)
      in
      let+ pairs = Rustsymex.map_list parts ~f:freshen in
      Typed.type_ (Typed.Expr.replace pairs (to_syn v))

  (* Assumes the validity invariants of [ty] for [v], including the constraints
     on the allocation information of its pointers, which only describe how
     pointers are represented, where [layouts] are the layouts of the type
     variables on the current path *)
  let assume_valid ~layouts (ty : Types.ty) (v : t) : unit Rustsymex.t =
    let open Rustsymex.Syntax in
    let* res, _ =
      Layout.SM.run_with_state ~state:layouts
        (Value_codec.validity ~alloc_info:true ty v (fun c _err ->
             let open Layout.SM.Syntax in
             let+ () = Layout.SM.assume [ c ] in
             Soteria.Soteria_std.Compo_res.Ok ()))
    in
    match res with
    | Soteria.Soteria_std.Compo_res.Ok () -> Rustsymex.return ()
    | _ -> failwith "Expected Ok in assume_valid"
end

(** The values that a client can build from their components, and move their
    components out of *)
type split = [ `Tuple | `Box ]

(** The values that a client can build from their components: those of [split],
    and references, whose single component is the borrowed argument *)
type kind = [ split | `Ref ]

(** How a value is disposed of: its drop is run, or it is forgotten and never
    dropped *)
type drop = [ `Run | `Forget ]

(** What a call runs: a function, with the generic arguments that instantiate
    it, starting with those of its impl, if it is a method, a struct literal,
    which builds a struct from its fields, an associated function of a type of
    another crate, given by its name, or the read of a field of a struct through
    a reference, or an assignment to it *)
type callee =
  | Fun of Types.fun_decl_ref
  | Literal of Types.type_decl_ref
  | Assoc of Types.type_decl_ref * string
  | Field of Types.type_decl_ref * Types.field_id
  | Assign of Types.type_decl_ref * Types.field_id

(* The generic arguments of [callee], and the generic parameters that they
   instantiate *)
let callee_generics = function
  | Fun { id; generics } -> ((Crate.get_fun id).generics, generics)
  | Literal { id; generics; _ }
  | Assoc ({ id; generics; _ }, _)
  | Field ({ id; generics; _ }, _)
  | Assign ({ id; generics; _ }, _) ->
      ((Crate.get_adt_raw id).generics, generics)

(* Whether [c] and [c'] run the same operation, whatever their generic
   arguments *)
let same_callee c c' =
  match (c, c') with
  | Fun f, Fun f' -> f.id = f'.id
  | Literal a, Literal a' -> a.id = a'.id
  | Assoc (a, name), Assoc (a', name') -> a.id = a'.id && name = name'
  | Field (a, field), Field (a', field') | Assign (a, field), Assign (a', field')
    ->
      a.id = a'.id && field = field'
  | _ -> false

(** A witness is either a primitive value, a value built from witnesses, or a
    function call preceded by the witnesses of its arguments and followed by a
    sequence of drops and memory accesses. The witness is safe code, and each
    statement reads every value that it moves or drops, as the analysis does.
    Succeeding memory accesses only occur when the function call outputs a
    reference.

    The variables of a witness are symbolic variables, which are printed as Rust
    variables: producing a summary renames them to fresh ones, so they are
    always distinct. A primitive value is named by its own variable, and a call
    by a variable [ret] for its output, whereas [result] is the variable holding
    the value that the witness describes: either [ret], the variable of a
    reference argument, or a component of either of them. A value built from its
    components is named by its own variable when it is borrowed, or when it is a
    reference that is itself borrowed, and its components are passed like
    arguments, possibly by reference. *)
type 'v expr =
  | Value of Types.ty * 'v
  | Build of kind * 'v * 'v arg list
  | Call of 'v call

and 'v call = {
  callee : callee;
  args : 'v arg list;
  ret : 'v;
  stmts : 'v stmt list;
  result : 'v;
}

and 'v arg = {
  ref_kind : Types.ref_kind option;
      (** The kind of reference that the value is passed by, if any *)
  value : 'v expr;
}

and 'v stmt =
  | Drop of 'v * [ `Value of [ drop | `Keep ] | `Place of [ drop | `Moved ] ]
      (** [Drop (var, how)] disposes of the value [var], or of the place [var]
          of a reference argument or of a value written behind a reference
          output. A place is declared in its own block, which ends here: its
          value is dropped at the end of the block, or it is wrapped in
          [ManuallyDrop] when forgotten, or it was moved out of the place. A
          [`Keep] value is neither dropped nor leaked: it is kept in a static
          until the end of the witness. *)
  | Read of 'v * 'v option
      (** Reads through a shared reference: the value is copied to the given
          variable, or the reference is retagged when the value is not [Copy] *)
  | Write of 'v * 'v expr * 'v
      (** Replaces the value behind a reference, and moves the old value to the
          given variable *)
  | Split of split * 'v * 'v list
      (** [Split (kind, var, vars)] moves the components of [var] to [vars] *)

type t = Value.t expr
type syn = Value.syn expr

let result = function
  | Value (_, v) | Build (_, v, _) -> v
  | Call { result; _ } -> result

(* Maps the values of a witness with [f], and its types with the type visitor
   [tys] *)
let rec map_values ?tys f = function
  | Value (ty, v) ->
      let ty = match tys with Some tys -> tys#visit_ty () ty | None -> ty in
      Value (ty, f v)
  | Build (kind, v, values) ->
      Build (kind, f v, List.map (map_values_arg ?tys f) values)
  | Call { callee; args; ret; stmts; result } ->
      let generics (a : Types.generic_args) =
        match tys with Some tys -> tys#visit_generic_args () a | None -> a
      in
      let callee =
        match callee with
        | Fun f -> Fun { f with generics = generics f.generics }
        | Literal a -> Literal { a with generics = generics a.generics }
        | Assoc (a, name) ->
            Assoc ({ a with generics = generics a.generics }, name)
        | Field (a, field) ->
            Field ({ a with generics = generics a.generics }, field)
        | Assign (a, field) ->
            Assign ({ a with generics = generics a.generics }, field)
      in
      let args = List.map (map_values_arg ?tys f) args in
      let stmts = List.map (map_values_stmt ?tys f) stmts in
      Call { callee; args; ret = f ret; stmts; result = f result }

and map_values_arg ?tys f arg = { arg with value = map_values ?tys f arg.value }

and map_values_stmt ?tys f = function
  | Drop (var, how) -> Drop (f var, how)
  | Read (var, copy) -> Read (f var, Option.map f copy)
  | Write (var, value, old) -> Write (f var, map_values ?tys f value, f old)
  | Split (kind, var, vars) -> Split (kind, f var, List.map f vars)

let iter_values w f = ignore (map_values (fun v -> Fun.const v (f v)) w)
let to_syn : t -> syn = map_values Value.to_syn
let subst (f : Value.syn -> Value.t) : syn -> t = map_values f
let rename_tvars r : syn -> syn = map_values ~tys:(Types.renaming r) Fun.id

(* Maps the values that the witness [w] takes, its leaves, in order with [f],
   which threads an accumulator *)
let rec fold_map_inputs f acc = function
  | Value (ty, v) -> f acc ty v
  | Build (kind, v, values) ->
      let acc, values = fold_map_args f acc values in
      (acc, Build (kind, v, values))
  | Call c ->
      let acc, args = fold_map_args f acc c.args in
      let acc, stmts =
        ListLabels.fold_left_map c.stmts ~init:acc ~f:(fun acc -> function
          | Write (var, value, old) ->
              let acc, value = fold_map_inputs f acc value in
              (acc, Write (var, value, old))
          | stmt -> (acc, stmt))
      in
      (acc, Call { c with args; stmts })

and fold_map_args f acc args =
  ListLabels.fold_left_map args ~init:acc ~f:(fun acc arg ->
      let acc, value = fold_map_inputs f acc arg.value in
      (acc, { arg with value }))

(* Keeps the result of the call of [w] at its end: the result was learned, so
   the analysed path never drops it, nor leaks what it holds *)
let keep_result = function
  | Call c ->
      Call { c with stmts = c.stmts @ [ Drop (c.result, `Value `Keep) ] }
  | w -> w

(** {2 The witness monad}

    A state monad over [Rustsymex], like [State.SM], whose state holds the
    witness of the current call, with its arguments and statements in reverse
    order. *)

type state = Value.t call option

let empty : state = None

(* A fresh variable that only names a value in the printed witness *)
let fresh_name () = Value.nondet (TScalar (TInteger (Unsigned Usize)))

(* The witness of an argument as a value: a reference is bound to its own
   variable *)
let of_arg = function
  | { ref_kind = None; value } -> Rustsymex.return value
  | arg -> Rustsymex.map (fun var -> Build (`Ref, var, [ arg ])) (fresh_name ())

module WM = struct
  type result = t

  include
    Soteria.Sym_states.State_monad.Make
      (Rustsymex)
      (struct
        type t = state
      end)

  open Syntax

  let update f : unit t = map_state (Option.map f)

  (* The output of the call is named by a dedicated variable, as its value may
     not be a variable: a struct is a tuple of variables, and a zero-sized value
     has none. *)
  let ret_var =
    let* state = get_state () in
    match state with
    | Some { ret; _ } -> return ret
    | None -> lift (fresh_name ())

  let with_call callee : unit t =
    let* ret = ret_var in
    set_state (Some { callee; args = []; ret; stmts = []; result = ret })

  let add_arg arg : unit t = update (fun c -> { c with args = arg :: c.args })

  let add_stmt stmt : unit t =
    update (fun c -> { c with stmts = stmt :: c.stmts })

  let set_result result : unit t = update (fun c -> { c with result })

  let run_with_witness ~witness (x : 'a t) : ('a * result) Rustsymex.t =
    let open Rustsymex.Syntax in
    let+ res, state = run_with_state ~state:witness x in
    match state with
    | Some c ->
        (res, Call { c with args = List.rev c.args; stmts = List.rev c.stmts })
    | None -> failwith "Expected a call in the witness"
end

(** {2 Concrete programs} *)

(** A witness whose values are paired with their instances in a model, the sizes
    of the type variables in that model, and the path of each function that it
    calls, with its type arguments *)
type program = {
  witness : (Value.syn * Value.syn) expr;
  sizes : (Types.TypeVarId.id * Z.t) list;
  boxed : (Types.TypeVarId.id * Z.t) list;
      (** The type variables at least of the size of a box, which hold one, so
          that the witness shows the bugs of dropping their values twice, or
          never, with the bytes that pad it to their size *)
  fun_names : (callee * string) list;
  live : (Types.TypeVarId.id * int) list;
      (** The number of values of each type variable that are live at the end of
          the witness of a leak; any other value left is leaked *)
}

(* A type variable is instantiated by a local struct of this name, with the size
   of its layout *)
let pp_ty_var ft id = Fmt.pf ft "T%d" (Types.TypeVarId.to_int id)

(* The calls of the witness [w] *)
let rec calls = function
  | Value _ -> []
  | Build (_, _, values) -> List.concat_map (fun arg -> calls arg.value) values
  | Call c ->
      (c :: List.concat_map (fun arg -> calls arg.value) c.args)
      @ List.concat_map
          (function Write (_, value, _) -> calls value | _ -> [])
          c.stmts

(* Prints the path of the function or struct [callee] with its generic
   arguments: the witness is a test within the analysed crate, which
   instantiates them explicitly *)
let pp_fun ft (callee : callee) =
  let env =
    PrintRust.mk_env ~in_crate:true ~ty_var_name:(Fmt.str "%a" pp_ty_var)
      (Crate.as_fmt_env ())
  in
  match callee with
  | Fun { id; generics } ->
      Fmt.pf ft "@[<h>%a@]"
        (PrintRust.pp_fun env ~generics ~normalize:Crate.normalize_visitor)
        (Crate.get_fun id)
  | Literal adt | Assoc (adt, _) | Field (adt, _) | Assign (adt, _) ->
      Fmt.pf ft "@[<h>%a@]" (PrintRust.pp_adt env ~turbofish:true) adt

(* The path of each function or struct that the witness [w] calls, with its type
   arguments *)
let fun_names w =
  ListLabels.map (calls w) ~f:(fun { callee; _ } ->
      (callee, Fmt.str "%a" pp_fun callee))

(* The type variables of the opaque values of the witness [w], and, if
   [in_calls], of the type arguments of its calls *)
let rec ty_vars ?(in_calls = true) = function
  | Value (TVar (Free id), _) -> [ id ]
  | Value _ -> []
  | Build (_, _, values) ->
      List.concat_map (fun arg -> ty_vars ~in_calls arg.value) values
  | Call { callee; args; stmts; _ } ->
      let _, generics = callee_generics callee in
      (if in_calls then
         List.concat_map
           (fun ty ->
             let ids = ref [] in
             Types.iter_ty ty (fun id -> ids := id :: !ids);
             List.rev !ids)
           generics.types
       else [])
      @ List.concat_map (fun arg -> ty_vars ~in_calls arg.value) args
      @ List.concat_map
          (function Write (_, value, _) -> ty_vars ~in_calls value | _ -> [])
          stmts

(** Instantiates the witness [w] with a model of the path condition [pcs], and
    type variables of the sizes in [layouts] in that model. The type variables
    of [sized] are those that the witness needs to be sized, if [pcs] allows it,
    and [live] gives the number of their values live at its end. *)
let program ?(sized = []) ?(live = []) ~pcs ~layouts (w : t) : program =
  let w = to_syn w in
  let ids = List.sort_uniq Types.TypeVarId.compare_id (ty_vars w) in
  (* Type variables are of the size of a box, which owns memory, or else larger,
     when [pcs] allows it. Otherwise, they are zero-sized, or else of size one;
     those of [sized] are of size one, or else not zero-sized. *)
  let pcs =
    let open Typed.Infix in
    let open Typed.Syntax in
    ListLabels.fold_left ids ~init:pcs ~f:(fun pcs id ->
        match List.assoc_opt id layouts with
        | None -> pcs
        | Some ({ size; _ } : Layout.Ctx.Var_layout.t) ->
            let with_ c =
              let pcs = Typed.Expr.of_value c :: pcs in
              Option.map (fun _ -> pcs) (Rustsymex.MonoSymex.model ~pcs)
            in
            let zero = size ==@ Usize.(0s) and one = size ==@ Usize.(1s) in
            let box_size = Typed.BitVec.usizeinz (Crate.pointer_size ()) in
            let boxed = size ==@ box_size and padded = box_size <=@ size in
            let prefs =
              if List.exists (Types.TypeVarId.equal_id id) sized then
                [ boxed; padded; one; Typed.not zero ]
              else [ boxed; padded; zero; one ]
            in
            Option.value ~default:pcs (List.find_map with_ prefs))
  in
  let model =
    match Rustsymex.MonoSymex.model ~pcs with
    | Some model -> model
    | None -> failwith "No model was found for the path condition of a witness"
  in
  let module Sv = Typed.Svalue in
  (* Variables that are not in the model are not constrained by [pcs], so they
     can take any value *)
  let concrete (v : Value.syn) =
    let missing_var var ty =
      let ty = Typed.untype_type ty in
      Typed.type_
      @@
      match (Sv.Var.Map.find_opt var model, ty) with
      | Some c, _ -> c
      | None, TBool -> Sv.Bool.v_false
      | None, TBitVector n -> Sv.BitVec.mk n Z.zero
      | None, TFloat fp -> Sv.Float.mk_bits fp Z.zero
      | None, _ -> Sv.mk_var var ty
    in
    Typed.Expr.of_value
    @@ fst (Typed.Expr.Subst.apply ~missing_var Typed.Expr.Subst.empty v)
  in
  (* A type variable without a layout has an unconstrained size, so it is of the
     size of a box *)
  let size id =
    match List.assoc_opt id layouts with
    | Some ({ size; _ } : Layout.Ctx.Var_layout.t) ->
        Option.get (Sv.BitVec.to_z (concrete (Typed.Expr.of_value size)))
    | None -> Z.of_int (Crate.pointer_size ())
  in
  {
    witness = map_values (fun v -> (v, concrete v)) w;
    sizes = List.map (fun id -> (id, size id)) ids;
    boxed =
      List.filter_map
        (fun id ->
          let padding = Z.sub (size id) (Z.of_int (Crate.pointer_size ())) in
          if Z.geq padding Z.zero then Some (id, padding) else None)
        ids;
    fun_names = fun_names w;
    live;
  }

(** {2 Printing}

    A witness is printed as a sequence of statements, which bind the arguments
    of each call before running it. *)

let pp_var ft (v : Value.syn) =
  match Typed.Svalue.kind v with
  | Var var -> Fmt.pf ft "v%d" (Typed.Svalue.Var.to_int var)
  | _ -> Fmt.failwith "Expected a variable in the witness: %a" Value.pp_syn v

(* The variables that the witness [w] borrows mutably *)
let rec mut_vars ~var = function
  | Value _ -> []
  | Build (_, _, values) -> List.concat_map (mut_arg_vars ~var) values
  | Call { args; stmts; _ } ->
      List.concat_map (mut_arg_vars ~var) args
      @ List.concat_map
          (function Write (_, value, _) -> mut_vars ~var value | _ -> [])
          stmts

and mut_arg_vars ~var { ref_kind; value } =
  let vars = mut_vars ~var value in
  if ref_kind = Some Types.RMut then var (result value) :: vars else vars

(* The variables that the witness [w] uses, rather than binds *)
let rec used_vars ~var = function
  | Value _ -> []
  | Build (_, _, values) -> List.concat_map (used_arg_vars ~var) values
  | Call { args; stmts; _ } ->
      List.concat_map (used_arg_vars ~var) args
      @ List.concat_map
          (function
            | Drop (v, `Value _) | Read (v, _) | Split (_, v, _) -> [ var v ]
            | Drop (_, `Place _) -> []
            | Write (v, value, _) ->
                var v :: used_arg_vars ~var { ref_kind = None; value })
          stmts

and used_arg_vars ~var { ref_kind; value } =
  let vars = used_vars ~var value in
  match (ref_kind, value) with
  | None, (Value _ | Build _) -> vars
  | _ -> var (result value) :: vars

let stmt_var = function
  | Drop (var, _) | Read (var, _) | Write (var, _, _) | Split (_, var, _) -> var

(* Prints a tuple of the elements [l], where a single element is followed by a
   comma *)
let pp_tuple pp ft = function
  | [ x ] -> Fmt.pf ft "(%a,)" pp x
  | l -> Fmt.pf ft "(%a)" (Fmt.list ~sep:(Fmt.any ", ") pp) l

(* The places of the reference arguments in [arg], at any depth of the values
   that it builds from their components *)
let rec arg_places ~var { ref_kind; value } =
  let inner =
    match value with
    | Build (_, _, values) -> List.concat_map (arg_places ~var) values
    | Value _ | Call _ -> []
  in
  if Option.is_some ref_kind then var (result value) :: inner else inner

(* The variables that the statement [stmt] binds *)
let bound_vars = function
  | Split (_, _, vars) -> vars
  | Write (_, _, old) -> [ old ]
  | Read (_, copy) -> Option.to_list copy
  | Drop _ -> []

(* The variables that the statement [stmt] uses *)
let stmt_used_vars ~var = function
  | Drop (_, `Place _) -> []
  | Write (v, value, _) ->
      var v :: used_arg_vars ~var { ref_kind = None; value }
  | stmt -> [ var (stmt_var stmt) ]

(* The name of the field [field] of the struct [adt] in an expression: its
   position in a tuple struct *)
let field_name adt field =
  let i = Types.FieldId.to_int field in
  match List.nth (Crate.as_struct adt) i with
  | { is_positional = true; _ } -> string_of_int i
  | { field_name; _ } -> field_name

(* Prints the name of [callee] in a report, without its generic arguments: the
   path of the function or struct, then the name of the associated function or
   of the field read or assigned *)
let pp_callee_name ft callee =
  let pp_adt ft (adt : Types.type_decl_ref) =
    Crate.pp_name ft (Crate.get_adt_raw adt.id).item_meta.name
  in
  match callee with
  | Fun { id; _ } -> Crate.pp_name ft (Crate.get_fun id).item_meta.name
  | Literal adt -> pp_adt ft adt
  | Assoc (adt, name) -> Fmt.pf ft "%a::%s" pp_adt adt name
  | Field (adt, field) -> Fmt.pf ft "%a::%s" pp_adt adt (field_name adt field)
  | Assign (adt, field) ->
      Fmt.pf ft "assignment to %a::%s" pp_adt adt (field_name adt field)

(* Prints the call of [callee], whose path [pp_fun] prints, on the arguments
   [args]: a function is applied to them, a struct literal takes them as its
   fields, by name unless it is a tuple struct, a field is read through the
   reference [args] holds, and assigned through the first of [args] the
   second *)
let pp_call pp_fun pp_arg ft (callee, args) =
  let pp_list pp = Fmt.list ~sep:(Fmt.any ", ") pp in
  match callee with
  | Literal adt -> (
      match Crate.as_struct adt with
      | { is_positional = false; _ } :: _ as fields ->
          let pp_field ft ((field : Types.field), arg) =
            Fmt.pf ft "%s: %a" field.field_name pp_arg arg
          in
          Fmt.pf ft "%a { %a }" pp_fun callee (pp_list pp_field)
            (List.combine fields args)
      | [] -> Fmt.pf ft "%a {}" pp_fun callee
      | _ -> Fmt.pf ft "%a(%a)" pp_fun callee (pp_list pp_arg) args)
  | Assoc (_, name) ->
      Fmt.pf ft "%a::%s(%a)" pp_fun callee name (pp_list pp_arg) args
  | Field (adt, field) -> (
      match args with
      | [ arg ] -> Fmt.pf ft "(%a).%s" pp_arg arg (field_name adt field)
      | _ -> failwith "Expected a single argument to a field read")
  | Assign (adt, field) -> (
      match args with
      | [ arg; value ] ->
          Fmt.pf ft "(%a).%s = %a" pp_arg arg (field_name adt field) pp_arg
            value
      | _ -> failwith "Expected two arguments to a field assignment")
  | Fun _ -> Fmt.pf ft "%a(%a)" pp_fun callee (pp_list pp_arg) args

(* Prints the statements running the witness [w], whose variables are given by
   [var]; [top] holds if nothing refers to the result of [w]. The places of
   [declared] are declared before their values are built, which are then
   assigned to them, in [ManuallyDrop] when they are never dropped. *)
let rec pp_stmts ~pp_fun ~var ~pp_value ~muts ~used ~declared ~top ft w =
  let module Sv = Typed.Svalue in
  let pp_name = pp_var in
  let pp_var ft v = pp_var ft (var v) in
  let mem v = List.exists (Sv.equal (var v)) in
  let pp_let_in muts ft v =
    Fmt.pf ft "let %s%a = " (if mem v muts then "mut " else "") pp_var v
  in
  let result_of = result in
  let manually_dropped =
    List.filter_map (function v, `Forget -> Some v | _ -> None) declared
  in
  (* How the result of [w] is assigned, when it is a declared place *)
  let assigned =
    List.find_map
      (fun (v, how) ->
        if Sv.equal v (var (result_of w)) then Some how else None)
      declared
  in
  (* Binds the result of [w] to the value printed by [pp] *)
  let pp_bind_result muts ft pp =
    match assigned with
    | None -> Fmt.pf ft "%a%t;" (pp_let_in muts) (result_of w) pp
    | Some `Forget ->
        Fmt.pf ft "%a = core::mem::ManuallyDrop::new(%t);" pp_var (result_of w)
          pp
    | Some (`Run | `Moved) -> Fmt.pf ft "%a = %t;" pp_var (result_of w) pp
  in
  match w with
  | Value (ty, v) ->
      Fmt.pf ft "@,";
      pp_bind_result muts ft (fun ft -> pp_value ft (ty, v))
  | Build _ ->
      let arg = { ref_kind = None; value = w } in
      pp_arg_stmts ~pp_fun ~var ~pp_value ~muts ~used ~declared ft arg;
      Fmt.pf ft "@,";
      pp_bind_result muts ft (fun ft ->
          pp_arg ~manually_dropped ~var ~pp_value ft arg)
  | Call { callee; args; ret; stmts; result } ->
      (* Each place freed by the statements is declared in its own block, which
         ends where it is freed: the place freed first is declared last *)
      let frees =
        List.filter_map
          (function Drop (v, `Place how) -> Some (var v, how) | _ -> None)
          stmts
      in
      (* When the path ends before a place is freed, it is declared before the
         blocks, as it outlives the places that are freed *)
      let unfreed =
        if List.is_empty frees then []
        else
          List.concat_map (arg_places ~var) args
          @ List.concat_map
              (function
                | Write (_, value, _) ->
                    arg_places ~var { ref_kind = None; value }
                | _ -> [])
              stmts
          |> List.filter (fun v ->
              not (List.exists (fun (f, _) -> Sv.equal f v) frees))
      in
      let declared = frees @ List.map (fun v -> (v, `Run)) unfreed @ declared in
      let manually_dropped =
        List.filter_map (function v, `Forget -> Some v | _ -> None) declared
      in
      let is_bound =
        ((not top) && Sv.equal (var ret) (var result))
        || List.exists
             (fun stmt -> Sv.equal (var ret) (var (stmt_var stmt)))
             stmts
      in
      (* The statements before the first place is freed, and after each *)
      let segments =
        List.fold_left
          (fun segs stmt ->
            match (stmt, segs) with
            | Drop (_, `Place _), _ -> [] :: segs
            | _, seg :: segs -> (stmt :: seg) :: segs
            | _, [] -> assert false)
          [ [] ] stmts
        |> List.rev_map List.rev
      in
      (* The variable that the block of the [i]-th place freed (from 1) binds,
         and that is used after it: the result, or a place moved out of *)
      let escaping i =
        let places = List.map fst (List.take i frees) in
        let bound =
          places
          @ (if is_bound then [ var ret ] else [])
          @ List.concat_map
              (fun seg -> List.map var (List.concat_map bound_vars seg))
              (List.take i segments)
        in
        let used =
          (if top then [] else [ var result ])
          @ List.concat_map
              (fun seg -> List.concat_map (stmt_used_vars ~var) seg)
              (List.drop i segments)
        in
        match List.filter (fun v -> List.exists (Sv.equal v) used) bound with
        | [] -> None
        | v :: vs when List.for_all (Sv.equal v) vs -> Some v
        | _ -> failwith "Expected at most one value to outlive a block"
      in
      let n = List.length frees in
      (* The result of [w] is bound by the outermost block, or by the call when
         no place is freed *)
      let binds_result =
        if n = 0 then is_bound && Sv.equal (var ret) (var result)
        else
          match escaping n with
          | Some v -> Sv.equal v (var result)
          | None -> false
      in
      if Option.is_some assigned && not binds_result then (
        (* The result is assigned the value of a block that binds it *)
        let declared =
          List.filter (fun (v, _) -> not (Sv.equal v (var result))) declared
        in
        let forget = assigned = Some `Forget in
        Fmt.pf ft "@,@[<v 4>%a = %s{" pp_var result
          (if forget then "core::mem::ManuallyDrop::new(" else "");
        pp_stmts ~pp_fun ~var ~pp_value ~muts ~used ~declared ~top:false ft w;
        Fmt.pf ft "@,%a@]@,}%s;" pp_var result (if forget then ")" else ""))
      else
        (* Within the blocks, only the variables that the call and its
           statements borrow mutably are mutable, and the result is mutable if
           it is borrowed mutably after the blocks *)
        let inner_muts = if n = 0 then muts else mut_vars ~var w in
        let count l = List.length (List.filter (Sv.equal (var result)) l) in
        let result_muts =
          if count muts > count inner_muts then [ var result ] else []
        in
        List.iter
          (fun v ->
            Fmt.pf ft "@,let %s%a;"
              (if List.exists (Sv.equal v) inner_muts then "mut " else "")
              pp_name v)
          unfreed;
        ListLabels.iteri (List.rev frees) ~f:(fun j (v, _) ->
            let i = n - j in
            Fmt.pf ft "@,@[<v 4>";
            (match escaping i with
            | Some e when i = n && Sv.equal e (var result) && assigned <> None
              ->
                Fmt.pf ft "%a = %s" pp_var result
                  (if assigned = Some `Forget then
                     "core::mem::ManuallyDrop::new("
                   else "")
            | Some e ->
                let muts =
                  if i = n && Sv.equal e (var result) then result_muts else []
                in
                Fmt.pf ft "let %s%a = "
                  (if List.exists (Sv.equal e) muts then "mut " else "")
                  pp_name e
            | None -> ());
            Fmt.pf ft "{@,let %s%a;"
              (if List.exists (Sv.equal v) inner_muts then "mut " else "")
              pp_name v);
        List.iter
          (pp_arg_stmts ~pp_fun ~var ~pp_value ~muts ~used ~declared ft)
          args;
        Fmt.pf ft "@,";
        if is_bound then
          if n = 0 && Sv.equal (var ret) (var result) then
            match assigned with
            | None -> pp_let_in muts ft ret
            | Some `Forget ->
                Fmt.pf ft "%a = core::mem::ManuallyDrop::new(" pp_var ret
            | Some (`Run | `Moved) -> Fmt.pf ft "%a = " pp_var ret
          else pp_let_in inner_muts ft ret;
        Fmt.pf ft "%a%s;"
          (pp_call pp_fun (pp_arg ~manually_dropped ~var ~pp_value))
          (callee, args)
          (if is_bound && n = 0 && assigned = Some `Forget then ")" else "");
        let pp_seg seg =
          List.iter
            (pp_stmt ~pp_fun ~var ~pp_value ~muts ~used ~declared ft)
            seg
        in
        List.iteri
          (fun i seg ->
            if i > 0 then (
              (match escaping i with
              | Some e -> Fmt.pf ft "@,%a" pp_name e
              | None -> ());
              Fmt.pf ft "@]@,}";
              match escaping i with
              | Some _ when i = n && assigned = Some `Forget -> Fmt.pf ft ");"
              | Some _ -> Fmt.pf ft ";"
              | None -> ());
            pp_seg seg)
          segments

(* Prints the statements binding an argument, unless it is a primitive value
   passed directly *)
and pp_arg_stmts ~pp_fun ~var ~pp_value ~muts ~used ~declared ft = function
  | { ref_kind = None; value = Value _ } -> ()
  | { ref_kind = None; value = Build (_, _, values) } ->
      List.iter
        (pp_arg_stmts ~pp_fun ~var ~pp_value ~muts ~used ~declared ft)
        values
  | { value; _ } ->
      pp_stmts ~pp_fun ~var ~pp_value ~muts ~used ~declared ~top:false ft value

(* [manually_dropped] holds the places wrapped in [ManuallyDrop], which
   references point to through it *)
and pp_arg ~manually_dropped ~var ~pp_value ft { ref_kind; value } =
  let pp_arg = pp_arg ~manually_dropped ~var ~pp_value in
  let pp_place ft v =
    let deref = List.exists (Typed.Svalue.equal (var v)) manually_dropped in
    Fmt.pf ft "%s%a" (if deref then "*" else "") pp_var (var v)
  in
  match (ref_kind, value) with
  | None, Value (ty, v) -> pp_value ft (ty, v)
  | None, Build (`Tuple, _, values) -> pp_tuple pp_arg ft values
  | None, Build (`Ref, _, [ arg ]) -> pp_arg ft arg
  | None, Build (`Ref, _, _) ->
      failwith "Expected a single component in a reference"
  | None, Build (`Box, _, values) ->
      Fmt.pf ft "Box::new(%a)" (Fmt.list ~sep:(Fmt.any ", ") pp_arg) values
  | Some Types.RShared, _ -> Fmt.pf ft "&%a" pp_place (result value)
  | Some RMut, _ -> Fmt.pf ft "&mut %a" pp_place (result value)
  | None, _ -> pp_var ft (var (result value))

and pp_stmt ~pp_fun ~var ~pp_value ~muts ~used ~declared ft stmt =
  let pp_var ft v = pp_var ft (var v) in
  (* A component that is not used is only dropped at the end of the witness *)
  let pp_bind ft v =
    let mem = List.exists (Typed.Svalue.equal (var v)) in
    if not (mem used) then Fmt.pf ft "_%a" pp_var v
    else Fmt.pf ft "%s%a" (if mem muts then "mut " else "") pp_var v
  in
  let manually_dropped =
    List.filter_map (function v, `Forget -> Some v | _ -> None) declared
  in
  match stmt with
  | Split (`Tuple, v, vars) ->
      Fmt.pf ft "@,let %a = %a;" (pp_tuple pp_bind) vars pp_var v
  (* The box is moved to a temporary, so that it is freed right away *)
  | Split (`Box, v, vars) ->
      Fmt.pf ft "@,let %a = *{ %a };"
        (Fmt.list ~sep:(Fmt.any ", ") pp_bind)
        vars pp_var v
  | Drop (v, `Value `Run) -> Fmt.pf ft "@,core::mem::drop(%a);" pp_var v
  | Drop (v, `Value `Forget) -> Fmt.pf ft "@,core::mem::forget(%a);" pp_var v
  (* Memory reachable from a static is not leaked *)
  | Drop (v, `Value `Keep) ->
      Fmt.pf ft
        "@,\
         @[<v 4>{@,\
         static KEEP: core::sync::atomic::AtomicPtr<()> = \
         core::sync::atomic::AtomicPtr::new(core::ptr::null_mut());@,\
         KEEP.store(alloc::boxed::Box::into_raw(alloc::boxed::Box::new(%a)) as \
         *mut (), core::sync::atomic::Ordering::SeqCst);@]@,\
         }"
        pp_var v
  | Drop (_, `Place _) ->
      failwith "Expected the end of a block instead of the drop of a place"
  | Read (v, Some copy) -> Fmt.pf ft "@,let _%a = *%a;" pp_var copy pp_var v
  | Read (v, None) -> Fmt.pf ft "@,core::hint::black_box(%a);" pp_var v
  | Write (v, value, old) ->
      let arg = { ref_kind = None; value } in
      pp_arg_stmts ~pp_fun ~var ~pp_value ~muts ~used ~declared ft arg;
      Fmt.pf ft "@,let %a = core::mem::replace(%a, %a);" pp_bind old pp_var v
        (pp_arg ~manually_dropped ~var ~pp_value)
        arg

let pp_syn ft (w : syn) =
  let var = Fun.id in
  let pp_value ft (_, v) = Value.pp_syn ft v in
  Fmt.pf ft "@[<v>%a@]"
    (pp_stmts ~pp_fun ~var ~pp_value ~declared:[] ~muts:(mut_vars ~var w)
       ~used:(used_vars ~var w) ~top:true)
    w

(** Prints the program [p] as a test running the statements of its witness; a
    witness of a [leak] checks that the values that it makes of type variables
    are dropped *)
let pp_program ~leak ft ({ witness; sizes; boxed; fun_names; live } : program) =
  let module Sv = Typed.Svalue in
  let size id = List.assoc id sizes in
  let padding id = List.assoc_opt id boxed in
  let pp_fun ft callee = Fmt.string ft (List.assoc callee fun_names) in
  (* A value of the type variable [id] *)
  let pp_make ft id =
    let n = size id in
    match padding id with
    | Some p when Z.gt p Z.zero ->
        Fmt.pf ft
          "%a(Some(alloc::boxed::Box::new(0)), \
           [core::mem::MaybeUninit::uninit(); %a])"
          pp_ty_var id Z.pp_print p
    | Some _ -> Fmt.pf ft "%a(Some(alloc::boxed::Box::new(0)))" pp_ty_var id
    | None ->
        if Z.gt n Z.zero then
          Fmt.pf ft "%a([core::mem::MaybeUninit::uninit(); %a])" pp_ty_var id
            Z.pp_print n
        else pp_ty_var ft id
  in
  (* The primitive values of a witness are scalars, opaque values or null raw
     pointers, and the model instantiates scalars with constants *)
  let pp_value ft ((ty : Types.ty), ((_, c) : Value.syn * Value.syn)) =
    let to_z = function
      | Some bits -> bits
      | None ->
          Fmt.failwith "Expected a constant in the witness: %a" Value.pp_syn c
    in
    let bits () = to_z (Sv.BitVec.to_z c) in
    match ty with
    | TVar (Free id) -> Fmt.pf ft "%a::new()" pp_ty_var id
    | TRawPtr (_, RMut) -> Fmt.string ft "core::ptr::null_mut()"
    | TRawPtr (_, RShared) -> Fmt.string ft "core::ptr::null()"
    | TScalar TBool -> Fmt.bool ft (not (Z.equal (bits ()) Z.zero))
    | TScalar TChar -> Fmt.pf ft "'\\u{%s}'" (Z.format "%x" (bits ()))
    | TScalar (TInteger (Signed ty)) ->
        let n = Sv.BitVec.bv_to_z true (Sv.size_of c.node.ty) (bits ()) in
        Fmt.pf ft "%a%s" Z.pp_print n (PrintRust.int_ty_name ty)
    | TScalar (TInteger (Unsigned ty)) ->
        Fmt.pf ft "%a%s" Z.pp_print (bits ()) (PrintRust.u_int_ty_name ty)
    | TScalar (TFloat ty) ->
        let bits = to_z (Option.bind Sv.BitVec.to_z (Sv.Float.to_bits_opt c)) in
        Fmt.pf ft "%s::from_bits(%s)"
          (PrintRust.float_ty_name ty)
          (Z.format "%#x" bits)
    | _ ->
        Fmt.failwith "Expected a scalar or opaque value in the witness: %a"
          Value.pp_syn c
  in
  let buf = Buffer.create 512 in
  let buf_ft = Format.formatter_of_buffer buf in
  Format.pp_set_geometry buf_ft ~max_indent:9998 ~margin:9999;
  (* The structs of type variables without values are never constructed *)
  let constructed = ty_vars ~in_calls:false witness in
  (* The derivable traits that the calls need each type variable to implement *)
  let bounds id =
    List.concat_map
      (fun { callee; _ } ->
        let params, generics = callee_generics callee in
        List.filter_map
          (fun clause ->
            match Bounds.derivable_bound clause with
            | Some (param, name)
              when Types.equal_ty (TVar (Free id))
                     (List.nth generics.types (Types.TypeVarId.to_int param)) ->
                Some name
            | _ -> None)
          params.trait_clauses)
      (calls witness)
    |> Bounds.with_supertraits
  in
  let pp_struct ft (id, n) =
    let is_constructed =
      List.exists (Types.TypeVarId.equal_id id) constructed
    in
    (* Its values are counted: dropping one that [new] did not make, such as a
       value dropped twice or one made of zeros, is undefined behaviour, as the
       analysis reports for the values of type variables *)
    Fmt.pf ft
      "@,\
       static %a_LIVE: core::sync::atomic::AtomicUsize = \
       core::sync::atomic::AtomicUsize::new(0);"
      pp_ty_var id;
    if not is_constructed then Fmt.pf ft "@,#[allow(dead_code)]";
    (* It is packed, as the analysis assumes that type variables are aligned to
       one byte; its box is optional, so that zeros are valid, as for
       [mem::zeroed]; its other bytes are uninitialised, as the analysis assumes
       they may be. Without a box, it accepts any bytes, following Soteria
       Rust's convention that type variables smaller than a pointer do *)
    (match padding id with
    | Some p ->
        let pp_padding ft p =
          if Z.gt p Z.zero then
            Fmt.pf ft ", #[allow(dead_code)] [core::mem::MaybeUninit<u8>; %a]"
              Z.pp_print p
        in
        Fmt.pf ft
          "@,\
           #[repr(packed)]@,\
           struct %a(#[allow(dead_code)] Option<alloc::boxed::Box<u8>>%a);"
          pp_ty_var id pp_padding p
    | None ->
        if Z.gt n Z.zero then
          Fmt.pf ft
            "@,struct %a(#[allow(dead_code)] [core::mem::MaybeUninit<u8>; %a]);"
            pp_ty_var id Z.pp_print n
        else Fmt.pf ft "@,struct %a;" pp_ty_var id);
    if is_constructed then
      Fmt.pf ft
        "@,\
         @[<v 4>impl %a {@,\
         @[<v 4>fn new() -> Self {@,\
         %a_LIVE.fetch_add(1, core::sync::atomic::Ordering::SeqCst);@,\
         %a@]@,\
         }@]@,\
         }"
        pp_ty_var id pp_ty_var id pp_make id;
    Fmt.pf ft
      "@,\
       @[<v 4>impl Drop for %a {@,\
       @[<v 4>fn drop(&mut self) {@,\
       @[<v 4>if %a_LIVE.fetch_sub(1, core::sync::atomic::Ordering::SeqCst) == \
       0 {@,\
       unsafe { core::hint::unreachable_unchecked() }@]@,\
       }@]@,\
       }@]@,\
       }"
      pp_ty_var id pp_ty_var id;
    List.iter (fun name -> Bounds.pp_impl pp_ty_var ft (id, name)) (bounds id)
  in
  (* Bound first, it is dropped last, once the witness has dropped all it holds:
     the values made by then that are still live, other than those it keeps or
     forgets, are leaked *)
  let pp_live_check ft ids =
    let pp_assert ft id =
      let n = Option.value ~default:0 (List.assoc_opt id live) in
      Fmt.pf ft
        "@,\
         assert_eq!(%a_LIVE.load(core::sync::atomic::Ordering::SeqCst), %d, \
         \"a %a is leaked\");"
        pp_ty_var id n pp_ty_var id
    in
    if leak && not (List.is_empty ids) then
      Fmt.pf ft
        "@,\
         struct Live;@,\
         @[<v 4>impl Drop for Live {@,\
         @[<v 4>fn drop(&mut self) {%a@]@,\
         }@]@,\
         }@,\
         let _live = Live;"
        (Fmt.list ~sep:Fmt.nop pp_assert)
        ids
  in
  let keeps =
    match witness with
    | Call { stmts; _ } -> List.exists [%matches? Drop (_, `Value `Keep)] stmts
    | Value _ | Build _ -> false
  in
  (* A test in a [no_std] crate can still name [alloc] *)
  let pp_alloc ft boxed =
    if keeps || not (List.is_empty boxed) then Fmt.pf ft "@,extern crate alloc;"
  in
  let var = fst in
  (* Zero-sized values are not leaked *)
  let sized =
    List.sort_uniq Types.TypeVarId.compare_id constructed
    |> List.filter (fun id -> Z.gt (size id) Z.zero)
  in
  Fmt.pf buf_ft "@[<v>#[test]@,@[<v 4>fn witness() {%a%a%a%a@]@,}@]@?" pp_alloc
    boxed
    (Fmt.list ~sep:Fmt.nop pp_struct)
    sizes pp_live_check sized
    (pp_stmts ~pp_fun ~var ~pp_value ~declared:[] ~muts:(mut_vars ~var witness)
       ~used:(used_vars ~var witness) ~top:true)
    witness;
  Fmt.string ft (Buffer.contents buf)
