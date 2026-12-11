Arguments are produced independently from each other
  $ ruxt two_ints.rs
  Compiling... done in <time>
  UB: undefined behaviour trap reached at two_ints.rs:3:17-52, witnessed by:
  #[test]
  fn witness() {
      crate::f(4294967295u32, 0u32);
  }
  [1]
