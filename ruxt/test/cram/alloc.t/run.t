Allocations of at most 1 GiB succeed, and those of more than 128 TiB fail; in
between, their outcome depends on the machine, and is not explored
  $ ruxt failed.rs
  Compiling... done in <time>
  Found type unsoundness, witnessed by:
  #[test]
  fn witness() {
      crate::first(211106232532992usize);
  }
  [1]
  $ ruxt huge.rs
  Compiling... done in <time>
  No type unsoundness found!
  $ ruxt large.rs
  Compiling... done in <time>
  Found type unsoundness, witnessed by:
  #[test]
  fn witness() {
      crate::large(1000usize);
  }
  [1]
