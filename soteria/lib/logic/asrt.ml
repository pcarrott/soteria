open Soteria_std
open Logs.Import
module Var = Symex.Var

module M (Symex : Symex.Base) = struct
  (** Atoms of separation logic assertions are SL assertions that do not contain
      separating conjunctions.

      This module contain the signature required of such atoms, and small
      combinators to build atoms. An assertion (described in [Asrt]) is a list
      of atoms. *)

  open Symex

  module type Base = Sym_states.Base.M(Symex).S

  type 'a atom = Spatial of 'a | Pure of Value.Expr.t
  [@@deriving show { with_path = false }]

  type 'a t = 'a atom list [@@deriving show { with_path = false }]

  let make ~spatial ~pure =
    List.map (fun x -> Pure x) (Value.Expr.simplify_conj pure)
    @ List.map (fun x -> Spatial x) spatial

  (** [Execute] contains the utilities to perform {e production} and
      {e consumption} of a given assertion, using the consumer and producer of
      the parameter [B]. *)
  module Execute (B : Base) = struct
    let produce_atom atom st =
      let open Producer.Syntax in
      match atom with
      | Spatial p -> B.produce p st
      | Pure f ->
          let+ () = Symex.Producer.produce_pure f in
          st

    let produce (asrt : B.syn t) (st : B.t option) : B.t option Producer.t =
      Producer.fold_list ~init:st ~f:(Fun.flip produce_atom) asrt

    let subst_covers subst expr =
      let exception Not_covered in
      try
        let () =
          ignore
          @@ Value.Expr.Subst.apply
               ~missing_var:(fun _ _ -> raise_notrace Not_covered)
               subst expr
        in
        true
      with Not_covered -> false

    let ins_outs (a : B.syn atom) =
      match a with Spatial p -> B.ins_outs p | Pure f -> ([ f ], [])

    (** The sides [(known, learned)] of the equality [f], if its variables are
        not all covered by the substitution, but those of [known] are and those
        of [learned] can be learned from the value of [known] *)
    let learnable_eq (subst : Value.Expr.Subst.t) f =
      let learnable syn =
        (* This value is toxic, do not use it in the symex! *)
        let dummy_value = Value.mk_var (Var.of_int 0) (Value.Expr.ty syn) in
        Option.is_some (Value.Expr.Subst.learn subst syn dummy_value)
      in
      match Value.Expr.as_eq f with
      | Some _ when subst_covers subst f -> None
      | Some (l, r) when subst_covers subst l && learnable r -> Some (l, r)
      | Some (l, r) when subst_covers subst r && learnable l -> Some (r, l)
      | _ -> None

    (** Returns whether the atom can be consumed. This is true only if
        - The substitution covers all in-parameters
        - All out-parameters are either known or can be learned

        or if the atom is an equality from which the variables it does not cover
        can be learned *)
    let is_consumable (subst : Value.Expr.Subst.t) (atom : B.syn atom) : bool =
      let ins, outs = ins_outs atom in
      let learnable_pairs =
        List.mapi
          (fun i syn ->
            let dummy_value =
              (* These values are toxic, do not use them in the symex! *)
              Value.mk_var (Var.of_int i) (Value.Expr.ty syn)
            in
            (syn, dummy_value))
          outs
      in
      (List.for_all (subst_covers subst) ins
      && List.for_all
           (fun (syn, v) ->
             (* Syn.learn returns [Some _] if we can learn everything *)
             Option.is_some (Value.Expr.Subst.learn subst syn v))
           learnable_pairs)
      ||
      match atom with
      | Pure f -> Option.is_some (learnable_eq subst f)
      | Spatial _ -> false

    let consume_atom atom st =
      let open Consumer.Syntax in
      [%l.debug "@[Consuming atom:@ %a@]" (pp_atom B.pp_syn) atom];
      match atom with
      | Spatial pred -> B.consume pred st
      | Pure f -> (
          let* subst = Consumer.expose_subst () in
          match learnable_eq subst f with
          | Some (known, learned) ->
              (* Learning checks the equality *)
              let* v = Consumer.apply_subst Fun.id known in
              let+ () = Consumer.learn_eq learned v in
              st
          | None ->
              let+ () = Symex.Consumer.consume_pure f in
              st)

    let consume_partial (asrt : B.syn t) (st : B.t option) :
        (B.syn t * B.t option, B.syn list) Consumer.t =
      let open Consumer.Syntax in
      let* subst = Consumer.expose_subst () in
      [%l.debug
        "@[<v>@[About to consume asrt:@ %a@]@ @[in subst:@ %a@]@ @[and current \
         state:@ %a@]@]"
        (pp B.pp_syn) asrt Value.Expr.Subst.pp subst (Fmt.Dump.option B.pp) st];
      let rec aux (remaining : B.syn t) (st : B.t option) :
          (B.syn t * B.t option, B.syn list) Consumer.t =
        let* subst = Consumer.expose_subst () in
        match List.find_with_rest (is_consumable subst) remaining with
        | None -> Consumer.ok (remaining, st)
        | Some (atom, rest) ->
            let* st' = consume_atom atom st in
            aux rest st'
      in
      aux asrt st

    let consume (asrt : B.syn t) (st : B.t option) :
        (B.t option, B.syn list) Consumer.t =
      let open Consumer.Syntax in
      let* remaining, st = consume_partial asrt st in
      if List.is_empty remaining then Consumer.ok st
      else
        let* subst = Consumer.expose_subst () in
        [%l.info
          "@[<v>Failed to consume assertion because I can't find any \
           consumable atom left given my current substitution.@.@[<v \
           2>Substitution:@ %a@]@.@[<v 2>Atoms left:@ %a@]@]"
          Value.Expr.Subst.pp subst (pp B.pp_syn) remaining];
        Consumer.lfail @@ Value.of_bool false
  end

  (** [Execute_partial] contains the utilities to perform {e production} and
      {e consumption} of a given assertion, using the consumer and producer of
      the parameter [B]. Unlike {!Execute}, the [consume] function may complete
      by learning {e partial substitutions}, i.e. substitutions that do not
      cover all free variables of the assertion being consumed.

      To achieve so, if there are leftover pure assertions to consume for which
      the free variables cannot be easily learned, we replace them by
      existential (bound) variables and send that query to the solver. *)
  module Execute_partial
      (B : Base)
      (Syn : sig
        (** [mk_exists binders exprs] is the conjunction of [exprs], where
            [binders] are bound by an existential quantifier. *)
        val mk_exists :
          (Var.t * 'a Value.ty) list -> Value.Expr.t list -> Value.Expr.t
      end) =
  struct
    include Execute (B)

    (** Given a list of expressions, returns the conjunction of all expressions
        where all free variables not covered by [subst] are bound by an
        existential quantifier. *)
    let bind_free_vars_to_exists (subst : Value.Expr.Subst.t)
        (exprs : Value.Expr.t list) : Value.Expr.t =
      let free_vars =
        let r = ref [] in
        ListLabels.iter exprs ~f:(fun expr ->
            Value.Expr.Subst.apply subst expr ~missing_var:(fun var ty ->
                let vars = !r in
                if not @@ List.mem (var, ty) vars then r := (var, ty) :: vars;
                Value.mk_var var ty)
            |> ignore);
        !r
      in
      Syn.mk_exists free_vars exprs

    let consume (asrt : B.syn t) (st : B.t option) :
        (B.t option, B.syn list) Consumer.t =
      let open Consumer.Syntax in
      let* remaining, st = consume_partial asrt st in
      if List.is_empty remaining then Consumer.ok st
      else
        let* subst = Consumer.expose_subst () in
        let* exprs =
          Consumer.map_list remaining ~f:(function
            | Pure expr -> Consumer.ok expr
            | Spatial _ ->
                [%l.info
                  "@[<v>Failed to consume assertion because I can't find any \
                   consumable atom left given my current substitution with \
                   spatial atoms remaining.@.@[<v 2>Substitution:@ %a@]@.@[<v \
                   2>Atoms left:@ %a@]@]"
                  Value.Expr.Subst.pp subst (pp B.pp_syn) remaining];
                Consumer.lfail @@ Value.of_bool false)
        in
        let exists = bind_free_vars_to_exists subst exprs in
        [%l.debug
          "@[<v>@[No consumable atom left given my current substitution with \
           only pure atoms remaining. About to consume asrt:@ %a@]@ @[in \
           subst:@ %a@]@]"
          Value.Expr.pp exists Value.Expr.Subst.pp subst];
        let+ () = Consumer.consume_pure exists in
        st
  end
end
