The components of a returned tuple are learned separately
  $ ruxt returned.rs
  Compiling... done in <time>
  UB: undefined behaviour trap reached at returned.rs:10:17-51, witnessed by:
  #[test]
  fn witness() {
      let v4 = crate::pair();
      let (_v2, v3) = v4;
      crate::check(v3);
  }
  [1]

A tuple argument is built from the summaries of its components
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
      crate::check((v2, 0u8));
  }
  [1]

The unit type is built without summaries
  $ ruxt unit.rs
  Compiling... done in <time>
  UB: undefined behaviour trap reached at unit.rs:10:17-51, witnessed by:
  #[test]
  fn witness() {
      let v3 = crate::from_unit(());
      crate::check(v3);
  }
  [1]

The components that cannot borrow from the arguments are learned
  $ ruxt borrowed.rs
  Compiling... done in <time>
  UB: undefined behaviour trap reached at borrowed.rs:16:17-51, witnessed by:
  #[test]
  fn witness() {
      let v4 = {
          let v2;
          v2 = crate::new();
          let v5 = crate::get(&v2);
          let (_v3, v4) = v5;
          v4
      };
      crate::check(v4);
  }
  [1]

The components that are not learned are dropped before the arguments they
borrow from
  $ ruxt drop_reads.rs
  Compiling... done in <time>
  No type unsoundness found!

Nested tuples behind mutable references are split
  $ ruxt mut_ref.rs
  Compiling... done in <time>
  UB: undefined behaviour trap reached at mut_ref.rs:14:17-51, witnessed by:
  #[test]
  fn witness() {
      let v7 = {
          let mut v7;
          let v3 = crate::flag();
          v7 = (0u8, ((v3,), 0u16));
          crate::set(&mut v7);
          v7
      };
      let (_v8, v9) = v7;
      let (v10, _v11) = v9;
      let (v12,) = v10;
      crate::check(v12);
  }
  [1]

Tuple arguments may hold references to places that we learn from
  $ ruxt ref_component.rs
  Compiling... done in <time>
  UB: undefined behaviour trap reached at ref_component.rs:14:17-51, witnessed by:
  #[test]
  fn witness() {
      let v2 = {
          let mut v2;
          v2 = crate::flag();
          crate::set((&mut v2, 0u8));
          v2
      };
      crate::check(v2);
  }
  [1]

References to tuples that hold references
  $ ruxt nested_ref.rs
  Compiling... done in <time>
  UB: undefined behaviour trap reached at nested_ref.rs:14:17-51, witnessed by:
  #[test]
  fn witness() {
      let v2 = {
          let mut v2;
          {
              let mut v4;
              v2 = crate::flag();
              v4 = (&mut v2, 0u8);
              crate::set(&mut v4);
          }
          v2
      };
      crate::check(v2);
  }
  [1]

Returned tuples may borrow from references within tuple arguments
  $ ruxt ref_returned.rs
  Compiling... done in <time>
  UB: undefined behaviour trap reached at ref_returned.rs:17:17-51, witnessed by:
  #[test]
  fn witness() {
      let v6 = {
          let v2;
          v2 = crate::new();
          let v7 = crate::get((&v2, 0u8));
          let (_v5, v6) = v7;
          v6
      };
      crate::check(v6);
  }
  [1]

