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

The realloc of libc moves the contents of a block to a new one and frees the
old one, unless the allocation fails, which keeps it; a size of 0 is UB
  $ ruxt realloc_ok.rs
  Compiling... done in <time>
  No type unsoundness found!
  $ ruxt realloc_grow.rs
  Compiling... done in <time>
  Found type unsoundness, witnessed by:
  #[test]
  fn witness() {
      crate::bad();
  }
  [1]
  $ ruxt realloc_stale.rs
  Compiling... done in <time>
  Found type unsoundness, witnessed by:
  #[test]
  fn witness() {
      crate::stale();
  }
  [1]
  $ ruxt realloc_zero.rs
  Compiling... done in <time>
  Found type unsoundness, witnessed by:
  #[test]
  fn witness() {
      crate::resize(0usize);
  }
  [1]
  $ ruxt realloc_failed.rs
  Compiling... done in <time>
  Found memory leak, witnessed by:
  #[test]
  fn witness() {
      crate::grow(211106232532992usize);
  }
  [1]
