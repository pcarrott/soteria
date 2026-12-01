The contents of a returned box are learned
  $ ruxt returned.rs
  Compiling... done in <time>
  Found type unsoundness, witnessed by:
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
  Found type unsoundness, witnessed by:
  #[test]
  fn witness() {
      let mut v2 = crate::flag();
      crate::set(&mut v2);
      crate::check(Box::new(v2));
  }
  [1]

A box may hold a reference to a place that we learn from
  $ ruxt reference.rs
  Compiling... done in <time>
  Found type unsoundness, witnessed by:
  #[test]
  fn witness() {
      let mut v2 = crate::flag();
      crate::set(Box::new(&mut v2));
      crate::check(v2);
  }
  [1]

A box with unsized contents is not supported
  $ ruxt unsized.rs
  Compiling... done in <time>
  No type unsoundness found!
