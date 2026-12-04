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

A value that holds a box of a trait object is analysed
  $ ruxt dyn_field.rs
  Compiling... done in <time>
  Found type unsoundness, witnessed by:
  #[test]
  fn witness() {
      let mut v2 = crate::new();
      crate::set(&mut v2);
  }
  [1]

A value that holds a box of a trait object is dropped by its glue
  $ ruxt dyn_drop.rs
  Compiling... done in <time>
  Found type unsoundness, witnessed by:
  #[test]
  fn witness() {
      let mut v2 = crate::new();
      let v5 = crate::f(&mut v2);
      let v4 = crate::none();
      let v3 = std::mem::replace(v5, v4);
      std::mem::drop(v3);
      crate::set(&mut v2);
  }
  [1]

A value that holds a trait object only behind a reference is still dropped
  $ ruxt dyn_ref.rs
  Compiling... done in <time>
  Found type unsoundness, witnessed by:
  #[test]
  fn witness() {
      let mut v13 = crate::new();
      let v1 = crate::g(&mut v13);
      std::mem::drop(v1);
      std::mem::drop(v13);
  }
  [1]

A trait object may bind regions of its own
  $ ruxt dyn_bound_region.rs
  Compiling... done in <time>
  Found type unsoundness, witnessed by:
  #[test]
  fn witness() {
      let mut v2 = crate::new();
      crate::set(&mut v2);
  }
  [1]
