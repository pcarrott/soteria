Witnesses instantiate the type variables of the functions that they call
  $ ruxt tvar_unused.rs
  Compiling... done in <time>
  Found type unsoundness, witnessed by:
  #[test]
  fn witness() {
      #[allow(dead_code)]
      struct T0;
      let v3 = crate::new::<T0>(3usize);
      crate::write::<T0>(&v3);
  }
  [1]
