open Soteria_std

(** Substitution over a {e built} [Svalue] module [V] (the result of
    {!Svalue.Make}), and the {!Symex.Value.Expr} interface that the symbolic
    execution engine expects. Provides capture-avoiding substitution
    ([Subst.apply]) and the equational learning used to grow substitutions. *)
module Make
    (Ext : Svalue.Value_ext)
    (V : module type of Svalue.Make (Ext) ()) =
struct
  module Svalue = V
  module Eval = Eval.Make (Ext) (V)
  open Svalue

  type t = Svalue.t [@@deriving show { with_path = false }]
  type ty = Svalue.ty [@@deriving show { with_path = false }]

  let ty (s : t) : ty = s.node.ty
  let[@inline] of_value v = v

  let as_eq (e : t) =
    match e.node.kind with Binop (Eq, l, r) -> Some (l, r) | _ -> None

  module Subst = struct
    module Raw_map = PatriciaTree.MakeMap (struct
      type t = Svalue.t [@@deriving show]

      let to_int = Svalue.unique_tag
    end)

    type t = Svalue.t Raw_map.t

    let extend s v subst = Raw_map.add_assert_new s v subst
    let pp = Raw_map.pp Svalue.pp
    let empty = Raw_map.empty

    let rec apply ~missing_var (s : t) (v : Svalue.t) =
      match Raw_map.find_opt v s with
      | Some v' -> (v', s)
      | None -> (
          match v.node.kind with
          | Var x ->
              let v' = missing_var x v.node.ty in
              let s = Raw_map.add v v' s in
              (v', s)
          | Bool _ | Float _ | BitVec _ -> (v, s)
          | Seq elements ->
              let elements, s = apply_list ~missing_var s elements in
              (Svalue.SSeq.mk ~seq_ty:v.node.ty elements, s)
          | Ptr (loc, ofs) ->
              let loc, s = apply ~missing_var s loc in
              let ofs, s = apply ~missing_var s ofs in
              (Ptr.mk loc ofs, s)
          | Unop (unop, v1) ->
              let v1, s = apply ~missing_var s v1 in
              (Eval.eval_unop unop v1, s)
          | Binop (binop, v1, v2) ->
              let v1, s = apply ~missing_var s v1 in
              let v2, s = apply ~missing_var s v2 in
              (Eval.eval_binop binop v1 v2, s)
          | Triop (triop, a, b, c) ->
              let a, s = apply ~missing_var s a in
              let b, s = apply ~missing_var s b in
              let c, s = apply ~missing_var s c in
              (Eval.eval_triop triop a b c, s)
          | Nop (nop, vs) ->
              let vs, s = apply_list ~missing_var s vs in
              (Eval.eval_nop nop vs, s)
          | Exists (vs, sv) ->
              let (vs, sv), s = apply_bound ~missing_var s vs sv in
              (Svalue.Bool.mk_exists vs sv, s)
          | Extension x ->
              let x, s = Ext.apply_subst apply ~missing_var s x in
              (Ext.mk ( <| ) v.node.ty x, s))

    and apply_list ~missing_var s vs =
      match vs with
      | [] -> ([], s)
      | v :: vs ->
          let v, s = apply ~missing_var s v in
          let vs, s = apply_list ~missing_var s vs in
          (v :: vs, s)

    and apply_bound ~missing_var s vs sv =
      (* [max_var_ind] returns the index of the freshest semantic variable used
         in [sv], which we use to create new fresh variables for the
         existential. *)
      let max_var_ind sv init =
        Svalue.iter_vars sv
        |> IterLabels.fold ~init ~f:(fun curr (var, _) ->
            let var = Var.to_int var in
            if var > curr then var else curr)
      in
      let max_var_ind, s =
        Svalue.iter_vars sv
        |> Iter.filter (fun var -> not @@ List.mem var vs)
        |> IterLabels.fold ~init:(0, s) ~f:(fun (curr, s) (var, ty) ->
            let syn_var = mk_var var ty in
            match Raw_map.find_opt syn_var s with
            | Some sv -> (max_var_ind sv curr, s)
            | None ->
                (* We call [missing_var] here to ensure that our fresh variables
                   do not clash with other unknown variables and then update [s]
                   so that [missing_var] is only called once. *)
                let sv = missing_var var ty in
                (max_var_ind sv curr, Raw_map.add syn_var sv s))
      in
      (* [subst_with_fresh] is the new substitution which extends [s] by binding
         each variable in [vs] to a fresh semantic variable. [fresh_vs] is a
         list with all the freshly created variables. [old_bindings] is a list
         of pairs [(syn_var, sem_var_opt)] where [sem_var_opt] is an optional
         variable: if [sem_var_opt] holds a value [sem_var], then the binding
         [(syn_var, sem_var)] existed in the original substitution and must be
         reverted at the end. *)
      let _, subst_with_fresh, fresh_vs, old_bindings =
        ListLabels.fold_left vs
          ~init:(max_var_ind + 1, s, [], [])
          ~f:(fun (curr_var_ind, s, vs, bs) (var, ty) ->
            let new_var = Var.of_int curr_var_ind in
            let syn_var, sem_var = (mk_var var ty, mk_var new_var ty) in
            let bs = (syn_var, Raw_map.find_opt syn_var s) :: bs in
            let s = Raw_map.add syn_var sem_var s in
            (curr_var_ind + 1, s, (new_var, ty) :: vs, bs))
      in
      (* Actually perform substitution *)
      let sv, subst_with_fresh = apply ~missing_var subst_with_fresh sv in
      (* Revert the dummy bindings *)
      let subst_after_pass =
        ListLabels.fold_left old_bindings ~init:subst_with_fresh
          ~f:(fun s -> function
          | syn_var, None -> Raw_map.remove syn_var s
          | syn_var, Some sem_var -> Raw_map.add syn_var sem_var s)
      in
      ((fresh_vs, sv), subst_after_pass)

    let is_known (s : t) (e : Svalue.t) : bool =
      let exception Not_covered in
      try
        let _ = apply ~missing_var:(fun _ _ -> raise_notrace Not_covered) s e in
        true
      with Not_covered -> false

    let rec learn (s : t) (e : Svalue.t) (v : Svalue.t) : t option =
      let open Syntaxes.Option in
      let/ () = if is_known s e then Some s else None in
      let value_of e = fst (apply ~missing_var:(fun _ _ -> assert false) s e) in
      match e.node.kind with
      | Var _ -> if Raw_map.mem e s then Some s else Some (extend e v s)
      (* Boolean negation: Not(e') = v => e' = Not(v) *)
      | Unop (Unop.Not, e') -> learn s e' (Bool.not v)
      (* Bitwise NOT is self-inverse: BvNot(e') = v => e' = BvNot(v) *)
      | Unop (Unop.BvNot, e') -> learn s e' (BitVec.not v)
      (* Arithmetic negation is self-inverse mod 2^n: Neg(e') = v => e' =
         Neg(v) *)
      | Unop (Unop.Neg _, e') -> learn s e' (BitVec.neg v)
      (* Bit extension: BvExtend(false, by)(e') = v => e' = extract(lower bits
         of v). This is valid whether the extension is signed or unsigned. *)
      | Unop (Unop.BvExtend (_, _by), e') ->
          let size = size_of e'.node.ty in
          learn s e' (BitVec.extract 0 (size - 1) v)
      (* BvOfBool maps false->0x0 and true->0x1. Only concrete cases are
         handled; any other value has no valid pre-image. *)
      | Unop (Unop.BvOfBool _, e') -> (
          match v.node.kind with
          | BitVec z when Z.equal z Z.zero -> learn s e' Bool.v_false
          | BitVec z when Z.equal z Z.one -> learn s e' Bool.v_true
          | _ -> None)
      (* Addition: e1 + c = v => e1 = v - c (or symmetrically) *)
      | Binop (Binop.Add _, e1, e2) ->
          if is_known s e1 then learn s e2 (BitVec.sub v (value_of e1))
          else if is_known s e2 then learn s e1 (BitVec.sub v (value_of e2))
          else None
      (* Subtraction: e1 - c = v => e1 = v + c, c - e2 = v => e2 = c - v *)
      | Binop (Binop.Sub _, e1, e2) ->
          if is_known s e1 then learn s e2 (BitVec.sub (value_of e1) v)
          else if is_known s e2 then learn s e1 (BitVec.add v (value_of e2))
          else None
      (* Multiplication by a known factor, against a product with the same
         factor: e1 * c = v1 * c => e1 = v1 (or symmetrically). This is one
         solution among others when the product overflows: [learn_eq] checks the
         equality. *)
      | Binop (Binop.Mul _, e1, e2) -> (
          match v.node.kind with
          | Binop (Binop.Mul _, v1, v2) ->
              if is_known s e2 then
                let c = value_of e2 in
                if Svalue.equal c v2 then learn s e1 v1
                else if Svalue.equal c v1 then learn s e1 v2
                else None
              else if is_known s e1 then
                let c = value_of e1 in
                if Svalue.equal c v2 then learn s e2 v1
                else if Svalue.equal c v1 then learn s e2 v2
                else None
              else None
          | _ -> None)
      (* XOR with a constant is self-inverse: e1 ^ c = v => e1 = v ^ c *)
      | Binop (Binop.BitXor, e1, e2) ->
          if is_known s e1 then learn s e2 (BitVec.xor v (value_of e1))
          else if is_known s e2 then learn s e1 (BitVec.xor v (value_of e2))
          else None
      (* Concatenation: e1 ++ e2 = v => split v into high and low parts *)
      | Binop (Binop.BvConcat, e1, e2) ->
          let size_e2 = size_of e2.node.ty in
          let size_e1 = size_of e1.node.ty in
          let v_e2 = BitVec.extract 0 (size_e2 - 1) v in
          let v_e1 = BitVec.extract size_e2 (size_e2 + size_e1 - 1) v in
          let* s = learn s e1 v_e1 in
          learn s e2 v_e2
      (* Extension values delegate to the extension declaration. *)
      | Extension x -> Ext.learn ( <| ) learn s x v
      (* Pointer: Ptr(loc_e, ofs_e) = Ptr(loc_v, ofs_v) => learn each
         component *)
      | Ptr (loc_e, ofs_e) ->
          let* s = learn s loc_e (Ptr.loc v) in
          learn s ofs_e (Ptr.ofs v)
      (* All other operations are not (safely) invertible. *)
      | _ -> None

    (* The maximal parts of [e] that [learn s] cannot learn from the matching
       parts of a value of the same shape. A part is learnable when [learn]
       learns it from a placeholder variable, which is distinct from the other
       placeholders and from the variables of [e] and [s], so that [learn]
       cannot cancel them out. *)
    let unlearnable_parts (s : t) (e : Svalue.t) =
      let max_var sv n =
        Iter.fold (fun n (x, _) -> max n (Var.to_int x)) n (Svalue.iter_vars sv)
      in
      let first = Raw_map.fold (fun k v n -> max_var k (max_var v n)) s 0 in
      let first = max_var e first + 1 in
      let rec parts ((s, acc, next) as st) (e : Svalue.t) =
        if is_known s e then st
        else
          match e.node.kind with
          | Ptr (e1, e2) | Binop (Binop.BvConcat, e1, e2) ->
              List.fold_left parts st [ e1; e2 ]
          | Binop (Binop.Mul _, e1, e2) when is_known s e1 -> parts st e2
          | Binop (Binop.Mul _, e1, e2) when is_known s e2 -> parts st e1
          | Extension x when Option.is_some (Ext.parts x) ->
              List.fold_left parts st (Option.get (Ext.parts x))
          | _ -> (
              match learn s e (mk_var (Var.of_int next) e.node.ty) with
              | Some s -> (s, acc, next + 1)
              | None when List.exists (Svalue.equal e) acc -> st
              | None -> (s, e :: acc, next))
      in
      let _, acc, _ = parts (s, [], first) e in
      List.rev acc

    (* Replaces each part of [pairs] by its value in [e] *)
    let replace pairs (e : Svalue.t) =
      let s = List.fold_left (fun s (p, v) -> Raw_map.add p v s) empty pairs in
      fst (apply ~missing_var:mk_var s e)
  end

  let subst (f : t -> t) (s : t) : t = f s
  let unlearnable_parts = Subst.unlearnable_parts
  let replace = Subst.replace

  (* Replaces the variables fixed to a constant by an atom with the constant in
     the other atoms, until no atom fixes a new variable *)
  let simplify_conj atoms =
    let is_const (v : t) =
      match v.node.kind with BitVec _ | Bool _ | Float _ -> true | _ -> false
    in
    let fixes (e : t) =
      match as_eq e with
      | Some (({ node = { kind = Var _; _ }; _ } as x), c) when is_const c ->
          Some (x, c)
      | Some (c, ({ node = { kind = Var _; _ }; _ } as x)) when is_const c ->
          Some (x, c)
      | _ -> None
    in
    let rec loop s atoms =
      let s' =
        List.fold_left
          (fun s' e ->
            match fixes e with
            | Some (x, c) when not (Subst.Raw_map.mem x s') ->
                Subst.Raw_map.add x c s'
            | _ -> s')
          s atoms
      in
      if s' == s then atoms
      else
        let apply e =
          match fixes e with
          | Some (x, c) when Svalue.equal (Subst.Raw_map.find x s') c -> e
          | _ -> fst (Subst.apply ~missing_var:mk_var s' e)
        in
        List.map apply atoms
        |> List.filter (fun e -> not (Svalue.equal e Svalue.Bool.v_true))
        |> loop s'
    in
    loop Subst.empty atoms
end
