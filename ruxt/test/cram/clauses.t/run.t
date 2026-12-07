Trait references to the clauses implied by impls are resolved once their
generic arguments are substituted
  $ ruxt pin_box.rs
  Compiling... done in <time>
  Found type unsoundness, witnessed by:
  #[test]
  fn witness() {
      struct T0;
      let mut v7 = crate::new::<T0>(T0);
      crate::bad::<T0>(&mut v7);
  }
  [1]
  $ ruxt closures.rs
  Compiling... done in <time>
  Found type unsoundness, witnessed by:
  #[test]
  fn witness() {
      crate::bad(6usize);
  }
  [1]
  $ ruxt fnmut_as_fnonce.rs
  Compiling... done in <time>
  Found type unsoundness, witnessed by:
  #[test]
  fn witness() {
      crate::bad(9223372036854775808usize);
  }
  [1]
  $ ruxt range_loop.rs --step-fuel 500
  Compiling... done in <time>
  Found type unsoundness, witnessed by:
  #[test]
  fn witness() {
      crate::oob_after_loop(12usize);
  }
  [1]
