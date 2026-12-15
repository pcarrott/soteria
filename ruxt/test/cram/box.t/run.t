The contents of a returned box are learned
  $ ruxt returned.rs
  Compiling... done in <time>
  UB: undefined behaviour trap reached at returned.rs:10:17-51, witnessed by:
  #[test]
  fn witness() {
      let v3 = crate::boxed();
      let v2 = *{ v3 };
      crate::check(v2);
  }
  [1]

A box argument is built from a summary of its contents
  $ ruxt argument.rs
  Compiling... done in <time>
  UB: undefined behaviour trap reached at argument.rs:13:17-51, witnessed by:
  #[test]
  fn witness() {
      let v2 = {
          let mut v2;
          v2 = crate::flag();
          crate::set(&mut v2);
          v2
      };
      crate::check(Box::new(v2));
  }
  [1]

Freeing the place behind a reference argument with the heap allocator is UB
  $ ruxt stack_place.rs
  Compiling... done in <time>
  Invalid free at stack_place.rs:10:13-48, witnessed by:
  #[test]
  fn witness() {
      let mut v3 = crate::Node { x: 0u8 };
      crate::free(&mut v3);
  }
  [1]

A box may hold a reference to a place that we learn from
  $ ruxt reference.rs
  Compiling... done in <time>
  UB: undefined behaviour trap reached at reference.rs:13:17-51, witnessed by:
  #[test]
  fn witness() {
      let v2 = {
          let mut v2;
          v2 = crate::flag();
          crate::set(Box::new(&mut v2));
          v2
      };
      crate::check(v2);
  }
  [1]

A box with unsized contents is not supported
  $ ruxt unsized.rs
  Compiling... done in <time>
  No type unsoundness found!

A value that holds a box of a trait object is analysed
  $ ruxt dyn_field.rs
  Compiling... done in <time>
  Null dereference at dyn_field.rs:13:13-21, witnessed by:
  #[test]
  fn witness() {
      let mut v2 = crate::new();
      crate::set(&mut v2);
  }
  [1]

A value that holds a box of a trait object is dropped by its glue
  $ ruxt dyn_drop.rs
  Compiling... done in <time>
  Null dereference at dyn_drop.rs:24:17-25, witnessed by:
  #[test]
  fn witness() {
      let mut v2 = {
          let mut v2;
          v2 = crate::new();
          let v5 = crate::f(&mut v2);
          let v4 = crate::none();
          let v3 = core::mem::replace(v5, v4);
          core::mem::drop(v3);
          v2
      };
      crate::set(&mut v2);
  }
  [1]

A value that holds a trait object only behind a reference is still dropped
  $ ruxt dyn_ref.rs
  Compiling... done in <time>
  Use after free in dyn_ref::g, witnessed by:
  #[test]
  fn witness() {
      {
          let mut v13;
          v13 = crate::new();
          let v1 = crate::g(&mut v13);
          core::mem::drop(v1);
      }
  }
  [1]

A trait object may bind regions of its own
  $ ruxt dyn_bound_region.rs
  Compiling... done in <time>
  Null dereference at dyn_bound_region.rs:14:13-21, witnessed by:
  #[test]
  fn witness() {
      let mut v2 = crate::new();
      crate::set(&mut v2);
  }
  [1]

A cycle of boxes whose drop changes nothing is dropped until the stack overflows
  $ ruxt cycle.rs
  Compiling... done in <time>
  No type unsoundness found!

The Drop impls of a cycle of boxes run again until the stack overflows
  $ ruxt cycle_drop.rs
  Compiling... done in <time>
  Use after free at cycle_drop.rs:13:17-44, witnessed by:
  #[test]
  fn witness() {
      {
          let mut v6;
          v6 = crate::new();
          crate::cycle(&mut v6);
      }
  }
  [1]

  $ ruxt cycle_lap3.rs --ignore-leaks
  Compiling... done in <time>
  Use after free at cycle_lap3.rs:17:16-43, witnessed by:
  #[test]
  fn witness() {
      {
          let mut v8;
          v8 = crate::new();
          crate::cycle(&mut v8);
      }
  }
  [1]

Freeing a box changes the state, so a cycle that does is dropped again
  $ ruxt cycle_free.rs
  Compiling... done in <time>
  Use after free in cycle_free::cycle, witnessed by:
  #[test]
  fn witness() {
      {
          let mut v6;
          v6 = crate::new();
          crate::cycle(&mut v6);
      }
  }
  [1]

A Drop impl is run with proofs of its clauses taken from its type
  $ ruxt vec_drop.rs
  Compiling... done in <time>
  Use after free in vec_drop::alias, witnessed by:
  #[test]
  fn witness() {
      {
          let mut v4;
          v4 = crate::new();
          crate::alias(&mut v4);
      }
  }
  [1]
