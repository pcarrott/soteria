The malloc of libc returns NULL for a size that no allocation may have, and a
pointer to free for a size of 0
  $ ruxt malloc_checked.rs
  Compiling... done in <time>
  No type unsoundness found!

  $ ruxt malloc_null.rs
  Compiling... done in <time>
  Found type unsoundness, witnessed by:
  #[test]
  fn witness() {
      crate::new(211106232532992usize);
  }
  [1]

  $ ruxt malloc_zero.rs
  Compiling... done in <time>
  Found type unsoundness, witnessed by:
  #[test]
  fn witness() {
      crate::new(0usize);
  }
  [1]
