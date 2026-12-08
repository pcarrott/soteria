Ensure we fail when in polymorphic mode with Obol
  $ soteria-rust exec trivial.rs --frontend obol --poly
  error: Fatal (Config): Obol does not support polymorphic analyses; use --frontend charon
  [124]

Simple polymorphic function with no polymorphic values
  $ soteria-rust exec trivial.rs --frontend charon --poly
  Compiling... done in <time>
  => Running trivial::trivial...
  note: trivial::trivial: done in <time>, ran 2 branches
  PC 1: (((((0x0000000000000010 +cks V|1|) -ck extend[u61](extract[0-2](V|1|))) <u 0x0000000000000008) && (0b000 != extract[0-2](V|1|))) || ((0b000 == extract[0-2](V|1|)) || (0x0000000000000000 != ((0x0000000000000010 +cks V|1|) -ck extend[u61](extract[0-2](V|1|)))))) /\
        (((((0x0000000000000010 +cks V|1|) -ck extend[u61](extract[0-2](V|1|))) <u 0x0000000000000008) && (0b000 != extract[0-2](V|1|))) || ((0b000 == extract[0-2](V|1|)) || (0x0000000000000000 <s ((0x0000000000000010 +cks V|1|) -ck extend[u61](extract[0-2](V|1|)))))) /\
        (((((0x0000000000000010 +cks V|1|) -ck extend[u61](extract[0-2](V|1|))) <u 0x0000000000000008) && (0b000 != extract[0-2](V|1|))) || ((0b000 == extract[0-2](V|1|)) || (0x0000000000000008 <=s ((0x0000000000000010 +cks V|1|) -ck extend[u61](extract[0-2](V|1|)))))) /\
        (((((0x0000000000000010 +cks V|1|) -ck extend[u61](extract[0-2](V|1|))) <u 0x0000000000000008) && (0b000 != extract[0-2](V|1|))) || ((0b000 == extract[0-2](V|1|)) ? (0x0000000000000000 == V|1|) : (0x0000000000000008 == ((0x0000000000000010 +cks V|1|) -ck extend[u61](extract[0-2](V|1|)))))) /\
        (((((0x0000000000000010 +cks V|1|) -ck extend[u61](extract[0-2](V|1|))) <u 0x0000000000000008) && (0b000 != extract[0-2](V|1|))) || ((0b000 == extract[0-2](V|1|)) ? (0x0000000000000000 == V|1|) : (0x0000000000000008 == ((0x0000000000000010 +cks V|1|) -ck extend[u61](extract[0-2](V|1|)))))) /\
        (V|1| <=u 0x00000000000003ff)
  PC 2: (((((0x0000000000000010 +cks V|1|) -ck extend[u61](extract[0-2](V|1|))) <u 0x0000000000000008) && (0b000 != extract[0-2](V|1|))) || ((0b000 == extract[0-2](V|1|)) || (0x0000000000000000 != ((0x0000000000000010 +cks V|1|) -ck extend[u61](extract[0-2](V|1|)))))) /\
        (((((0x0000000000000010 +cks V|1|) -ck extend[u61](extract[0-2](V|1|))) <u 0x0000000000000008) && (0b000 != extract[0-2](V|1|))) || ((0b000 == extract[0-2](V|1|)) || (0x0000000000000000 <s ((0x0000000000000010 +cks V|1|) -ck extend[u61](extract[0-2](V|1|)))))) /\
        (((((0x0000000000000010 +cks V|1|) -ck extend[u61](extract[0-2](V|1|))) <u 0x0000000000000008) && (0b000 != extract[0-2](V|1|))) || ((0b000 == extract[0-2](V|1|)) || (0x0000000000000008 <=s ((0x0000000000000010 +cks V|1|) -ck extend[u61](extract[0-2](V|1|)))))) /\
        ((0b000 == extract[0-2](V|1|)) || (0x0000000000000008 <=u ((0x0000000000000010 +cks V|1|) -ck extend[u61](extract[0-2](V|1|))))) /\
        ((0b000 == extract[0-2](V|1|)) ? (0x0000000000000000 != V|1|) : (0x0000000000000008 != ((0x0000000000000010 +cks V|1|) -ck extend[u61](extract[0-2](V|1|))))) /\
        ((0b000 == extract[0-2](V|1|)) || (0x0000000000000008 <=u ((0x0000000000000010 +cks V|1|) -ck extend[u61](extract[0-2](V|1|))))) /\
        ((0b000 == extract[0-2](V|1|)) ? (0x0000000000000008 <u (0x0000000000000008 +cks V|1|)) : (0x0000000000000008 <u ((0x0000000000000010 +cks V|1|) -ck extend[u61](extract[0-2](V|1|))))) /\
        (V|1| <=u 0x00000000000003ff)
  
Ensure generic args are passed through function calls and not lost
  $ soteria-rust exec subst_generics.rs --frontend charon --poly
  Compiling... done in <time>
  => Running subst_generics::wrap_stuff...
  note: subst_generics::wrap_stuff: done in <time>, ran 1 branch
  PC 1: empty
  
Try creating a generic vec
  $ soteria-rust exec vec.rs --frontend charon --poly
  Compiling... done in <time>
  => Running vec::with_capacity_wrong...
  error: vec::with_capacity_wrong: found issues in <time>, errors in 1 branch (out of 2)
  error: Panic: assertion failed: my_vec.capacity() == 10 in vec::with_capacity_wrong
      --> vec.rs:6:4
    3 |    #[soteria::test]
    4 | /  fn with_capacity_wrong<T>() {
    5 | |      let my_vec: Vec<T> = Vec::with_capacity(10);
    6 | |      assert!(my_vec.capacity() == 10);
      | |     ^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^
      | |     |
      | |     Triggering operation
      | |     2: Call trace
      | \---------------------------------------' 1: Entry point
    7 |    }
  PC 1: (0x0000000000000000 == V|1|) /\ (0x0000000000000000 == V|1|)
  
  => Running vec::with_capacity...
  note: vec::with_capacity: done in <time>, ran 2 branches
  PC 1: (0x0000000000000000 == V|1|) /\ (0x0000000000000000 == V|1|)
  PC 2: (V|2| <u (0x7fffffffffffffff - (0x000000000000000a *cku V|1|))) /\
        (0x0000000000000001 <=u V|1|) /\ (V|1| <=u 0x00000000000003ff) /\
        (0x0000000000000001 <=u V|2|)
  
  [1]

Try generics when moving them between argumen ts
  $ soteria-rust exec moving_generics.rs --frontend charon --poly
  Compiling... done in <time>
  => Running moving_generics::two_generics...
  note: moving_generics::two_generics: done in <time>, ran 3 branches
  PC 1: (V|1| <u V|2|) /\ (V|1| <=u 0x00000000000003ff) /\
        (V|2| <=u 0x00000000000003ff)
  PC 2: (V|2| <=u V|1|) /\ (V|2| <u V|1|) /\ (V|1| <=u 0x00000000000003ff) /\
        (V|2| <=u 0x00000000000003ff)
  PC 3: (V|2| <=u V|1|) /\ (V|1| <=u V|2|) /\ (V|1| <=u 0x00000000000003ff) /\
        (V|2| <=u 0x00000000000003ff) /\ (V|1| == V|2|)
  
Try const generics
  $ soteria-rust exec const_generics.rs --frontend charon --poly
  Compiling... done in <time>
  => Running const_generics::test_concrete_const_generic...
  note: const_generics::test_concrete_const_generic: done in <time>, ran 1 branch
  PC 1: empty
  
  => Running const_generics::test_concrete_const_generic_vanish...
  note: const_generics::test_concrete_const_generic_vanish: done in <time>, ran 0 branches
  
  
  => Running const_generics::test_poly_const_generic...
  note: const_generics::test_poly_const_generic: done in <time>, ran 1 branch
  PC 1: (0x0000000000000000 == V|1|) /\ (0x0000000000000000 == V|1|)
  
  => Running const_generics::test_poly_const_generic2...
  note: const_generics::test_poly_const_generic2: done in <time>, ran 6 branches
  PC 1: (0x0000000000000002 <=u V|1|) /\ (V|1| != 0x0000000000000008) /\
        (V|1| != 0x000000000000000f) /\ (V|1| != 0x00000000000000ff)
  PC 2: (V|1| == 0x00000000000000ff) /\ (V|1| == 0x00000000000000ff)
  PC 3: (V|1| == 0x000000000000000f) /\ (V|1| == 0x000000000000000f)
  PC 4: (V|1| == 0x0000000000000008) /\ (V|1| == 0x0000000000000008)
  PC 5: (0x0000000000000001 == V|1|) /\ (0x0000000000000001 == V|1|)
  PC 6: (0x0000000000000000 == V|1|) /\ (0x0000000000000000 == V|1|)
  
Test generating nondeterministic values of type T
  $ soteria-rust exec nondet_t.rs --frontend charon --poly
  Compiling... done in <time>
  => Running nondet_t::nondet_t...
  note: nondet_t::nondet_t: done in <time>, ran 2 branches
  PC 1: (0x0000000000000000 == V|2|) /\ (0x0000000000000000 == V|2|)
  PC 2: (0x0000000000000001 <=u V|2|) /\ (V|2| <=u 0x00000000000003ff)
  
Test linked lists, to ensure dropping the list works despite the generic type
  $ soteria-rust exec linked_list.rs --frontend charon --poly
  Compiling... done in <time>
  => Running linked_list::test_linked_list...
  note: linked_list::test_linked_list: done in <time>, ran 3 branches
  PC 1: ((0b000 == extract[0-2](V|2|)) || (((0x0000000000000008 +ck V|2|) -ck extend[u61](extract[0-2](V|2|))) <=s 0x7ffffffffffffff7)) /\
        (((0b000 == extract[0-2](V|2|)) || (0b000 == extract[0-2](((0x0000000000000008 +ck V|2|) -ck extend[u61](extract[0-2](V|2|)))))) ? ((0b000 == extract[0-2](V|2|)) || (((0x0000000000000008 +ck V|2|) -ck extend[u61](extract[0-2](V|2|))) != 0xfffffffffffffff8)) : (0x0000000000000000 != ((0x0000000000000010 +cks ((0x0000000000000008 +ck V|2|) -ck extend[u61](extract[0-2](V|2|)))) - extend[u61](extract[0-2](((0x0000000000000008 +ck V|2|) -ck extend[u61](extract[0-2](V|2|)))))))) /\
        (((0b000 == extract[0-2](V|2|)) || (0b000 == extract[0-2](((0x0000000000000008 +ck V|2|) -ck extend[u61](extract[0-2](V|2|)))))) ? ((0b000 == extract[0-2](V|2|)) || (((0x0000000000000008 +ck V|2|) -ck extend[u61](extract[0-2](V|2|))) != 0xfffffffffffffff8)) : (0x0000000000000000 != ((0x0000000000000010 +cks ((0x0000000000000008 +ck V|2|) -ck extend[u61](extract[0-2](V|2|)))) - extend[u61](extract[0-2](((0x0000000000000008 +ck V|2|) -ck extend[u61](extract[0-2](V|2|)))))))) /\
        (((0b000 == extract[0-2](V|2|)) || (0b000 == extract[0-2](((0x0000000000000008 +ck V|2|) -ck extend[u61](extract[0-2](V|2|)))))) ? ((0b000 == extract[0-2](V|2|)) || ((0x0000000000000008 +cks ((0x0000000000000008 +ck V|2|) -ck extend[u61](extract[0-2](V|2|)))) <=u 0x7fffffffffffffff)) : (((0x0000000000000010 +cks ((0x0000000000000008 +ck V|2|) -ck extend[u61](extract[0-2](V|2|)))) - extend[u61](extract[0-2](((0x0000000000000008 +ck V|2|) -ck extend[u61](extract[0-2](V|2|)))))) <=u 0x7fffffffffffffff)) /\
        (((0b000 == extract[0-2](V|2|)) || (0b000 == extract[0-2](((0x0000000000000008 +ck V|2|) -ck extend[u61](extract[0-2](V|2|)))))) ? ((0b000 == extract[0-2](V|2|)) || ((0x0000000000000008 +cks ((0x0000000000000008 +ck V|2|) -ck extend[u61](extract[0-2](V|2|)))) <=u 0x0000000040000000)) : (((0x0000000000000010 +cks ((0x0000000000000008 +ck V|2|) -ck extend[u61](extract[0-2](V|2|)))) - extend[u61](extract[0-2](((0x0000000000000008 +ck V|2|) -ck extend[u61](extract[0-2](V|2|)))))) <=u 0x0000000040000000)) /\
        (((0b000 == extract[0-2](V|2|)) || (0b000 == extract[0-2](((0x0000000000000008 +ck V|2|) -ck extend[u61](extract[0-2](V|2|)))))) ? ((0b000 == extract[0-2](V|2|)) ? ((V|3| ++ 0b000) <u (0x7ffffffffffffff7 - V|2|)) : ((V|3| ++ 0b000) <u (0x7ffffffffffffff7 - ((0x0000000000000008 +ck V|2|) -ck extend[u61](extract[0-2](V|2|)))))) : ((V|3| ++ 0b000) <u (0x7fffffffffffffff - ((0x0000000000000010 +cks ((0x0000000000000008 +ck V|2|) -ck extend[u61](extract[0-2](V|2|)))) - extend[u61](extract[0-2](((0x0000000000000008 +ck V|2|) -ck extend[u61](extract[0-2](V|2|))))))))) /\
        (0x0000000000000008 <=u (V|3| ++ 0b000)) /\
        (((0b000 == extract[0-2](V|2|)) || (0b000 == extract[0-2](((0x0000000000000008 +ck V|2|) -ck extend[u61](extract[0-2](V|2|)))))) ? ((0b000 == extract[0-2](V|2|)) || (0xfffffffffffffff8 <s ((0x0000000000000008 +ck V|2|) -ck extend[u61](extract[0-2](V|2|))))) : (0x0000000000000000 <s ((0x0000000000000010 +cks ((0x0000000000000008 +ck V|2|) -ck extend[u61](extract[0-2](V|2|)))) - extend[u61](extract[0-2](((0x0000000000000008 +ck V|2|) -ck extend[u61](extract[0-2](V|2|)))))))) /\
        (((0b000 == extract[0-2](V|2|)) || (0b000 == extract[0-2](((0x0000000000000008 +ck V|2|) -ck extend[u61](extract[0-2](V|2|)))))) ? ((0b000 == extract[0-2](V|2|)) || (0xfffffffffffffff8 <s ((0x0000000000000008 +ck V|2|) -ck extend[u61](extract[0-2](V|2|))))) : (0x0000000000000000 <s ((0x0000000000000010 +cks ((0x0000000000000008 +ck V|2|) -ck extend[u61](extract[0-2](V|2|)))) - extend[u61](extract[0-2](((0x0000000000000008 +ck V|2|) -ck extend[u61](extract[0-2](V|2|)))))))) /\
        ((0b000 == extract[0-2](V|2|)) ? (0x0000000000000000 == V|2|) : (0x0000000000000000 == ((0x0000000000000008 +ck V|2|) -ck extend[u61](extract[0-2](V|2|))))) /\
        ((0b000 == extract[0-2](V|2|)) || (0b000 == extract[0-2](((0x0000000000000008 +ck V|2|) -ck extend[u61](extract[0-2](V|2|)))))) /\
        ((0b000 == extract[0-2](V|2|)) ? ((0b000 == extract[0-2](V|2|)) || (((0x0000000000000008 +ck V|2|) -ck extend[u61](extract[0-2](V|2|))) <=s V|2|)) : ((0b000 != extract[0-2](V|2|)) || (V|2| <=s ((0x0000000000000008 +ck V|2|) -ck extend[u61](extract[0-2](V|2|)))))) /\
        ((0b000 == extract[0-2](V|2|)) || (0x0000000000000000 <=s ((0x0000000000000008 +ck V|2|) -ck extend[u61](extract[0-2](V|2|))))) /\
        ((0b000 == extract[0-2](V|2|)) || (((0x0000000000000008 +ck V|2|) -ck extend[u61](extract[0-2](V|2|))) != 0xfffffffffffffff8)) /\
        (0x0000000000000000 == V|2|) /\
        (0b0000000000000000000000000000000000000000000000000000000000001 <=u V|3|) /\
        (0x0000000000000000 == V|2|) /\
        ((((0b000 == extract[0-2](V|2|)) || (0b000 == extract[0-2](((0x0000000000000008 +ck V|2|) -ck extend[u61](extract[0-2](V|2|)))))) ? ((0b000 == extract[0-2](V|2|)) ? (0x0000000000000008 +cks V|2|) : (0x0000000000000008 +cks ((0x0000000000000008 +ck V|2|) -ck extend[u61](extract[0-2](V|2|))))) : ((0x0000000000000010 +cks ((0x0000000000000008 +ck V|2|) -ck extend[u61](extract[0-2](V|2|)))) - extend[u61](extract[0-2](((0x0000000000000008 +ck V|2|) -ck extend[u61](extract[0-2](V|2|))))))) == ((0b000 == extract[0-2](V|2|)) ? (0x0000000000000008 +ck V|2|) : (0x0000000000000008 +ck ((0x0000000000000008 +ck V|2|) -ck extend[u61](extract[0-2](V|2|))))))
  PC 2: ((0b000 == extract[0-2](V|2|)) || (((0x0000000000000008 +ck V|2|) -ck extend[u61](extract[0-2](V|2|))) <=s 0x7ffffffffffffff7)) /\
        (((0b000 == extract[0-2](V|2|)) || (0b000 == extract[0-2](((0x0000000000000008 +ck V|2|) -ck extend[u61](extract[0-2](V|2|)))))) ? ((0b000 == extract[0-2](V|2|)) || (((0x0000000000000008 +ck V|2|) -ck extend[u61](extract[0-2](V|2|))) != 0xfffffffffffffff8)) : (0x0000000000000000 != ((0x0000000000000010 +cks ((0x0000000000000008 +ck V|2|) -ck extend[u61](extract[0-2](V|2|)))) - extend[u61](extract[0-2](((0x0000000000000008 +ck V|2|) -ck extend[u61](extract[0-2](V|2|)))))))) /\
        (((0b000 == extract[0-2](V|2|)) || (0b000 == extract[0-2](((0x0000000000000008 +ck V|2|) -ck extend[u61](extract[0-2](V|2|)))))) ? ((0b000 == extract[0-2](V|2|)) || (((0x0000000000000008 +ck V|2|) -ck extend[u61](extract[0-2](V|2|))) != 0xfffffffffffffff8)) : (0x0000000000000000 != ((0x0000000000000010 +cks ((0x0000000000000008 +ck V|2|) -ck extend[u61](extract[0-2](V|2|)))) - extend[u61](extract[0-2](((0x0000000000000008 +ck V|2|) -ck extend[u61](extract[0-2](V|2|)))))))) /\
        (((0b000 == extract[0-2](V|2|)) || (0b000 == extract[0-2](((0x0000000000000008 +ck V|2|) -ck extend[u61](extract[0-2](V|2|)))))) ? ((0b000 == extract[0-2](V|2|)) || ((0x0000000000000008 +cks ((0x0000000000000008 +ck V|2|) -ck extend[u61](extract[0-2](V|2|)))) <=u 0x7fffffffffffffff)) : (((0x0000000000000010 +cks ((0x0000000000000008 +ck V|2|) -ck extend[u61](extract[0-2](V|2|)))) - extend[u61](extract[0-2](((0x0000000000000008 +ck V|2|) -ck extend[u61](extract[0-2](V|2|)))))) <=u 0x7fffffffffffffff)) /\
        (((0b000 == extract[0-2](V|2|)) || (0b000 == extract[0-2](((0x0000000000000008 +ck V|2|) -ck extend[u61](extract[0-2](V|2|)))))) ? ((0b000 == extract[0-2](V|2|)) || ((0x0000000000000008 +cks ((0x0000000000000008 +ck V|2|) -ck extend[u61](extract[0-2](V|2|)))) <=u 0x0000000040000000)) : (((0x0000000000000010 +cks ((0x0000000000000008 +ck V|2|) -ck extend[u61](extract[0-2](V|2|)))) - extend[u61](extract[0-2](((0x0000000000000008 +ck V|2|) -ck extend[u61](extract[0-2](V|2|)))))) <=u 0x0000000040000000)) /\
        (((0b000 == extract[0-2](V|2|)) || (0b000 == extract[0-2](((0x0000000000000008 +ck V|2|) -ck extend[u61](extract[0-2](V|2|)))))) ? ((0b000 == extract[0-2](V|2|)) ? ((V|3| ++ 0b000) <u (0x7ffffffffffffff7 - V|2|)) : ((V|3| ++ 0b000) <u (0x7ffffffffffffff7 - ((0x0000000000000008 +ck V|2|) -ck extend[u61](extract[0-2](V|2|)))))) : ((V|3| ++ 0b000) <u (0x7fffffffffffffff - ((0x0000000000000010 +cks ((0x0000000000000008 +ck V|2|) -ck extend[u61](extract[0-2](V|2|)))) - extend[u61](extract[0-2](((0x0000000000000008 +ck V|2|) -ck extend[u61](extract[0-2](V|2|))))))))) /\
        (0x0000000000000008 <=u (V|3| ++ 0b000)) /\
        (((0b000 == extract[0-2](V|2|)) || (0b000 == extract[0-2](((0x0000000000000008 +ck V|2|) -ck extend[u61](extract[0-2](V|2|)))))) ? ((0b000 == extract[0-2](V|2|)) || (0xfffffffffffffff8 <s ((0x0000000000000008 +ck V|2|) -ck extend[u61](extract[0-2](V|2|))))) : (0x0000000000000000 <s ((0x0000000000000010 +cks ((0x0000000000000008 +ck V|2|) -ck extend[u61](extract[0-2](V|2|)))) - extend[u61](extract[0-2](((0x0000000000000008 +ck V|2|) -ck extend[u61](extract[0-2](V|2|)))))))) /\
        (((0b000 == extract[0-2](V|2|)) || (0b000 == extract[0-2](((0x0000000000000008 +ck V|2|) -ck extend[u61](extract[0-2](V|2|)))))) ? ((0b000 == extract[0-2](V|2|)) || (0xfffffffffffffff8 <s ((0x0000000000000008 +ck V|2|) -ck extend[u61](extract[0-2](V|2|))))) : (0x0000000000000000 <s ((0x0000000000000010 +cks ((0x0000000000000008 +ck V|2|) -ck extend[u61](extract[0-2](V|2|)))) - extend[u61](extract[0-2](((0x0000000000000008 +ck V|2|) -ck extend[u61](extract[0-2](V|2|)))))))) /\
        ((0b000 == extract[0-2](V|2|)) ? (0x0000000000000000 != V|2|) : (0x0000000000000000 != ((0x0000000000000008 +ck V|2|) -ck extend[u61](extract[0-2](V|2|))))) /\
        ((0b000 == extract[0-2](V|2|)) ? (0x0000000000000000 <s V|2|) : (0x0000000000000000 <s ((0x0000000000000008 +ck V|2|) -ck extend[u61](extract[0-2](V|2|))))) /\
        (((0b000 == extract[0-2](V|2|)) || (0b000 == extract[0-2](((0x0000000000000008 +ck V|2|) -ck extend[u61](extract[0-2](V|2|)))))) ? ((0b000 == extract[0-2](V|2|)) ? ((0b000 == extract[0-2](V|2|)) || (((0x0000000000000008 +ck V|2|) -ck extend[u61](extract[0-2](V|2|))) <=s (0x0000000000000008 +cks V|2|))) : ((0b000 != extract[0-2](V|2|)) || (V|2| <=s (0x0000000000000008 +cks ((0x0000000000000008 +ck V|2|) -ck extend[u61](extract[0-2](V|2|))))))) : (((0x0000000000000008 +ck V|2|) -ck extend[u61](extract[0-2](V|2|))) <=s ((0x0000000000000010 +cks ((0x0000000000000008 +ck V|2|) -ck extend[u61](extract[0-2](V|2|)))) - extend[u61](extract[0-2](((0x0000000000000008 +ck V|2|) -ck extend[u61](extract[0-2](V|2|)))))))) /\
        ((0b000 == extract[0-2](V|2|)) || (0b000 == extract[0-2](((0x0000000000000008 +ck V|2|) -ck extend[u61](extract[0-2](V|2|)))))) /\
        ((0b000 == extract[0-2](V|2|)) ? ((0b000 == extract[0-2](V|2|)) || (((0x0000000000000008 +ck V|2|) -ck extend[u61](extract[0-2](V|2|))) <=s V|2|)) : ((0b000 != extract[0-2](V|2|)) || (V|2| <=s ((0x0000000000000008 +ck V|2|) -ck extend[u61](extract[0-2](V|2|)))))) /\
        ((0b000 == extract[0-2](V|2|)) || (0x0000000000000000 <=s ((0x0000000000000008 +ck V|2|) -ck extend[u61](extract[0-2](V|2|))))) /\
        ((0b000 == extract[0-2](V|2|)) || (((0x0000000000000008 +ck V|2|) -ck extend[u61](extract[0-2](V|2|))) != 0xfffffffffffffff8)) /\
        ((0b000 == extract[0-2](V|2|)) ? ((0x0000000000000008 +cks V|2|) <=u (0x0000000000000008 +ck V|2|)) : ((0x0000000000000008 +cks ((0x0000000000000008 +ck V|2|) -ck extend[u61](extract[0-2](V|2|)))) <=u (0x0000000000000008 +ck ((0x0000000000000008 +ck V|2|) -ck extend[u61](extract[0-2](V|2|)))))) /\
        (0b000 != extract[0-2](V|2|)) /\
        (V|2| <u ((0x0000000000000008 +ck V|2|) -ck extend[u61](extract[0-2](V|2|)))) /\
        (V|2| != ((0b000 == extract[0-2](V|2|)) ? V|2| : ((0x0000000000000008 +ck V|2|) -ck extend[u61](extract[0-2](V|2|))))) /\
        (0x0000000000000000 <=s ((0x0000000000000008 +ck V|2|) -ck extend[u61](extract[0-2](V|2|)))) /\
        (((0x0000000000000008 +ck V|2|) -ck extend[u61](extract[0-2](V|2|))) <=s 0x7ffffffffffffff7) /\
        (((0x0000000000000008 +ck V|2|) -ck extend[u61](extract[0-2](V|2|))) != 0xfffffffffffffff8) /\
        (0xfffffffffffffff8 <s ((0x0000000000000008 +ck V|2|) -ck extend[u61](extract[0-2](V|2|)))) /\
        (V|2| <=s (0x0000000000000008 +cks ((0x0000000000000008 +ck V|2|) -ck extend[u61](extract[0-2](V|2|))))) /\
        (V|2| <=u (0x0000000000000008 +ck ((0x0000000000000008 +ck V|2|) -ck extend[u61](extract[0-2](V|2|))))) /\
        (0x0000000000000001 <=u V|2|) /\ (V|2| <=u 0x00000000000003ff) /\
        (0b0000000000000000000000000000000000000000000000000000000000001 <=u V|3|) /\
        ((((0b000 == extract[0-2](V|2|)) || (0b000 == extract[0-2](((0x0000000000000008 +ck V|2|) -ck extend[u61](extract[0-2](V|2|)))))) ? ((0b000 == extract[0-2](V|2|)) ? (0x0000000000000008 +cks V|2|) : (0x0000000000000008 +cks ((0x0000000000000008 +ck V|2|) -ck extend[u61](extract[0-2](V|2|))))) : ((0x0000000000000010 +cks ((0x0000000000000008 +ck V|2|) -ck extend[u61](extract[0-2](V|2|)))) - extend[u61](extract[0-2](((0x0000000000000008 +ck V|2|) -ck extend[u61](extract[0-2](V|2|))))))) == ((0b000 == extract[0-2](V|2|)) ? (0x0000000000000008 +ck V|2|) : (0x0000000000000008 +ck ((0x0000000000000008 +ck V|2|) -ck extend[u61](extract[0-2](V|2|))))))
  PC 3: ((0b000 == extract[0-2](V|2|)) || (((0x0000000000000008 +ck V|2|) -ck extend[u61](extract[0-2](V|2|))) <=s 0x7ffffffffffffff7)) /\
        (((0b000 == extract[0-2](V|2|)) || (0b000 == extract[0-2](((0x0000000000000008 +ck V|2|) -ck extend[u61](extract[0-2](V|2|)))))) ? ((0b000 == extract[0-2](V|2|)) || (((0x0000000000000008 +ck V|2|) -ck extend[u61](extract[0-2](V|2|))) != 0xfffffffffffffff8)) : (0x0000000000000000 != ((0x0000000000000010 +cks ((0x0000000000000008 +ck V|2|) -ck extend[u61](extract[0-2](V|2|)))) - extend[u61](extract[0-2](((0x0000000000000008 +ck V|2|) -ck extend[u61](extract[0-2](V|2|)))))))) /\
        (((0b000 == extract[0-2](V|2|)) || (0b000 == extract[0-2](((0x0000000000000008 +ck V|2|) -ck extend[u61](extract[0-2](V|2|)))))) ? ((0b000 == extract[0-2](V|2|)) || (((0x0000000000000008 +ck V|2|) -ck extend[u61](extract[0-2](V|2|))) != 0xfffffffffffffff8)) : (0x0000000000000000 != ((0x0000000000000010 +cks ((0x0000000000000008 +ck V|2|) -ck extend[u61](extract[0-2](V|2|)))) - extend[u61](extract[0-2](((0x0000000000000008 +ck V|2|) -ck extend[u61](extract[0-2](V|2|)))))))) /\
        (((0b000 == extract[0-2](V|2|)) || (0b000 == extract[0-2](((0x0000000000000008 +ck V|2|) -ck extend[u61](extract[0-2](V|2|)))))) ? ((0b000 == extract[0-2](V|2|)) || ((0x0000000000000008 +cks ((0x0000000000000008 +ck V|2|) -ck extend[u61](extract[0-2](V|2|)))) <=u 0x7fffffffffffffff)) : (((0x0000000000000010 +cks ((0x0000000000000008 +ck V|2|) -ck extend[u61](extract[0-2](V|2|)))) - extend[u61](extract[0-2](((0x0000000000000008 +ck V|2|) -ck extend[u61](extract[0-2](V|2|)))))) <=u 0x7fffffffffffffff)) /\
        (((0b000 == extract[0-2](V|2|)) || (0b000 == extract[0-2](((0x0000000000000008 +ck V|2|) -ck extend[u61](extract[0-2](V|2|)))))) ? ((0b000 == extract[0-2](V|2|)) || ((0x0000000000000008 +cks ((0x0000000000000008 +ck V|2|) -ck extend[u61](extract[0-2](V|2|)))) <=u 0x0000000040000000)) : (((0x0000000000000010 +cks ((0x0000000000000008 +ck V|2|) -ck extend[u61](extract[0-2](V|2|)))) - extend[u61](extract[0-2](((0x0000000000000008 +ck V|2|) -ck extend[u61](extract[0-2](V|2|)))))) <=u 0x0000000040000000)) /\
        (((0b000 == extract[0-2](V|2|)) || (0b000 == extract[0-2](((0x0000000000000008 +ck V|2|) -ck extend[u61](extract[0-2](V|2|)))))) ? ((0b000 == extract[0-2](V|2|)) ? ((V|3| ++ 0b000) <u (0x7ffffffffffffff7 - V|2|)) : ((V|3| ++ 0b000) <u (0x7ffffffffffffff7 - ((0x0000000000000008 +ck V|2|) -ck extend[u61](extract[0-2](V|2|)))))) : ((V|3| ++ 0b000) <u (0x7fffffffffffffff - ((0x0000000000000010 +cks ((0x0000000000000008 +ck V|2|) -ck extend[u61](extract[0-2](V|2|)))) - extend[u61](extract[0-2](((0x0000000000000008 +ck V|2|) -ck extend[u61](extract[0-2](V|2|))))))))) /\
        (0x0000000000000008 <=u (V|3| ++ 0b000)) /\
        (((0b000 == extract[0-2](V|2|)) || (0b000 == extract[0-2](((0x0000000000000008 +ck V|2|) -ck extend[u61](extract[0-2](V|2|)))))) ? ((0b000 == extract[0-2](V|2|)) || (0xfffffffffffffff8 <s ((0x0000000000000008 +ck V|2|) -ck extend[u61](extract[0-2](V|2|))))) : (0x0000000000000000 <s ((0x0000000000000010 +cks ((0x0000000000000008 +ck V|2|) -ck extend[u61](extract[0-2](V|2|)))) - extend[u61](extract[0-2](((0x0000000000000008 +ck V|2|) -ck extend[u61](extract[0-2](V|2|)))))))) /\
        (((0b000 == extract[0-2](V|2|)) || (0b000 == extract[0-2](((0x0000000000000008 +ck V|2|) -ck extend[u61](extract[0-2](V|2|)))))) ? ((0b000 == extract[0-2](V|2|)) || (0xfffffffffffffff8 <s ((0x0000000000000008 +ck V|2|) -ck extend[u61](extract[0-2](V|2|))))) : (0x0000000000000000 <s ((0x0000000000000010 +cks ((0x0000000000000008 +ck V|2|) -ck extend[u61](extract[0-2](V|2|)))) - extend[u61](extract[0-2](((0x0000000000000008 +ck V|2|) -ck extend[u61](extract[0-2](V|2|)))))))) /\
        ((0b000 == extract[0-2](V|2|)) ? (0x0000000000000000 != V|2|) : (0x0000000000000000 != ((0x0000000000000008 +ck V|2|) -ck extend[u61](extract[0-2](V|2|))))) /\
        ((0b000 == extract[0-2](V|2|)) ? (0x0000000000000000 <s V|2|) : (0x0000000000000000 <s ((0x0000000000000008 +ck V|2|) -ck extend[u61](extract[0-2](V|2|))))) /\
        (((0b000 == extract[0-2](V|2|)) || (0b000 == extract[0-2](((0x0000000000000008 +ck V|2|) -ck extend[u61](extract[0-2](V|2|)))))) ? ((0b000 == extract[0-2](V|2|)) ? ((0b000 == extract[0-2](V|2|)) || (((0x0000000000000008 +ck V|2|) -ck extend[u61](extract[0-2](V|2|))) <=s (0x0000000000000008 +cks V|2|))) : ((0b000 != extract[0-2](V|2|)) || (V|2| <=s (0x0000000000000008 +cks ((0x0000000000000008 +ck V|2|) -ck extend[u61](extract[0-2](V|2|))))))) : (((0x0000000000000008 +ck V|2|) -ck extend[u61](extract[0-2](V|2|))) <=s ((0x0000000000000010 +cks ((0x0000000000000008 +ck V|2|) -ck extend[u61](extract[0-2](V|2|)))) - extend[u61](extract[0-2](((0x0000000000000008 +ck V|2|) -ck extend[u61](extract[0-2](V|2|)))))))) /\
        ((0b000 == extract[0-2](V|2|)) || (0b000 == extract[0-2](((0x0000000000000008 +ck V|2|) -ck extend[u61](extract[0-2](V|2|)))))) /\
        ((0b000 == extract[0-2](V|2|)) ? ((0b000 == extract[0-2](V|2|)) || (((0x0000000000000008 +ck V|2|) -ck extend[u61](extract[0-2](V|2|))) <=s V|2|)) : ((0b000 != extract[0-2](V|2|)) || (V|2| <=s ((0x0000000000000008 +ck V|2|) -ck extend[u61](extract[0-2](V|2|)))))) /\
        ((0b000 == extract[0-2](V|2|)) || (0x0000000000000000 <=s ((0x0000000000000008 +ck V|2|) -ck extend[u61](extract[0-2](V|2|))))) /\
        ((0b000 == extract[0-2](V|2|)) || (((0x0000000000000008 +ck V|2|) -ck extend[u61](extract[0-2](V|2|))) != 0xfffffffffffffff8)) /\
        ((0b000 == extract[0-2](V|2|)) ? ((0x0000000000000008 +cks V|2|) <=u (0x0000000000000008 +ck V|2|)) : ((0x0000000000000008 +cks ((0x0000000000000008 +ck V|2|) -ck extend[u61](extract[0-2](V|2|)))) <=u (0x0000000000000008 +ck ((0x0000000000000008 +ck V|2|) -ck extend[u61](extract[0-2](V|2|)))))) /\
        ((0b000 == extract[0-2](V|2|)) || (((0x0000000000000008 +ck V|2|) -ck extend[u61](extract[0-2](V|2|))) <=u V|2|)) /\
        ((0b000 == extract[0-2](V|2|)) || (V|2| <=u ((0x0000000000000008 +ck V|2|) -ck extend[u61](extract[0-2](V|2|))))) /\
        ((0b000 == extract[0-2](V|2|)) ? ((0b000 == extract[0-2](V|2|)) || (V|2| <s (0x0000000000000008 +ck ((0x0000000000000008 +ck V|2|) -ck extend[u61](extract[0-2](V|2|)))))) : ((0b000 != extract[0-2](V|2|)) || (((0x0000000000000008 +ck V|2|) -ck extend[u61](extract[0-2](V|2|))) <s (0x0000000000000008 +ck V|2|)))) /\
        ((0b000 == extract[0-2](V|2|)) || (0xfffffffffffffff8 <s ((0x0000000000000008 +ck V|2|) -ck extend[u61](extract[0-2](V|2|))))) /\
        ((0b000 == extract[0-2](V|2|)) || (V|2| <=s (0x0000000000000008 +cks ((0x0000000000000008 +ck V|2|) -ck extend[u61](extract[0-2](V|2|)))))) /\
        ((0b000 == extract[0-2](V|2|)) ? ((0b000 == extract[0-2](V|2|)) || (((0x0000000000000008 +ck V|2|) -ck extend[u61](extract[0-2](V|2|))) <=u (0x0000000000000008 +ck V|2|))) : ((0b000 != extract[0-2](V|2|)) || (V|2| <=u (0x0000000000000008 +ck ((0x0000000000000008 +ck V|2|) -ck extend[u61](extract[0-2](V|2|))))))) /\
        ((0b000 == extract[0-2](V|2|)) || (((0x0000000000000008 +ck V|2|) -ck extend[u61](extract[0-2](V|2|))) != 0xfffffffffffffff8)) /\
        ((0b000 == extract[0-2](V|2|)) || (((0x0000000000000008 +ck V|2|) -ck extend[u61](extract[0-2](V|2|))) != 0xfffffffffffffff8)) /\
        (0x0000000000000001 <=u V|2|) /\ (V|2| <=u 0x00000000000003ff) /\
        (0b0000000000000000000000000000000000000000000000000000000000001 <=u V|3|) /\
        ((((0b000 == extract[0-2](V|2|)) || (0b000 == extract[0-2](((0x0000000000000008 +ck V|2|) -ck extend[u61](extract[0-2](V|2|)))))) ? ((0b000 == extract[0-2](V|2|)) ? (0x0000000000000008 +cks V|2|) : (0x0000000000000008 +cks ((0x0000000000000008 +ck V|2|) -ck extend[u61](extract[0-2](V|2|))))) : ((0x0000000000000010 +cks ((0x0000000000000008 +ck V|2|) -ck extend[u61](extract[0-2](V|2|)))) - extend[u61](extract[0-2](((0x0000000000000008 +ck V|2|) -ck extend[u61](extract[0-2](V|2|))))))) == ((0b000 == extract[0-2](V|2|)) ? (0x0000000000000008 +ck V|2|) : (0x0000000000000008 +ck ((0x0000000000000008 +ck V|2|) -ck extend[u61](extract[0-2](V|2|))))))
  

Reading the metadata of a pointer to a generic slice
  $ soteria-rust exec slice_metadata.rs --frontend charon --poly
  Compiling... done in <time>
  => Running slice_metadata::main...
  note: slice_metadata::main: done in <time>, ran 1 branch
  PC 1: empty
  

A promoted constant pointing to a local of its initialiser
  $ soteria-rust exec promoted_ref.rs --frontend charon --poly
  Compiling... done in <time>
  => Running promoted_ref::main...
  note: promoted_ref::main: done in <time>, ran 1 branch
  PC 1: empty
  

Trait methods called with generics that differ from those of their impl or trait
  $ soteria-rust exec trait_swapped_generics.rs --frontend charon --poly
  Compiling... done in <time>
  => Running trait_swapped_generics::impl_method...
  note: trait_swapped_generics::impl_method: done in <time>, ran 1 branch
  PC 1: (V|1| <=u 0x00000000000003ff)
  
  => Running trait_swapped_generics::default_method...
  note: trait_swapped_generics::default_method: done in <time>, ran 1 branch
  PC 1: (V|1| <=u 0x00000000000003ff)
  

Option-like enums, such as Option and Result, have the layout of their field
when it qualifies for the null pointer optimization, with the other variant as
zero; enums with repr(C) or an integer repr keep a tag
  $ soteria-rust exec npo.rs --frontend charon --poly
  Compiling... done in <time>
  => Running npo::option...
  note: npo::option: done in <time>, ran 1 branch
  PC 1: empty
  
  => Running npo::result...
  note: npo::result: done in <time>, ran 1 branch
  PC 1: empty
  
  => Running npo::option_like...
  note: npo::option_like: done in <time>, ran 1 branch
  PC 1: empty
  
  => Running npo::not_option_like...
  note: npo::not_option_like: done in <time>, ran 1 branch
  PC 1: empty
  
