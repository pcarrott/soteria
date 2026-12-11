The malloc of libc returns NULL for a size that no allocation may have, and a
pointer to free for a size of 0
  $ ruxt malloc_checked.rs
  Compiling... done in <time>
  No type unsoundness found!

  $ ruxt malloc_null.rs
  Compiling... done in <time>
  Null dereference at malloc_null.rs:13:17-23, witnessed by:
  #[test]
  fn witness() {
      crate::new(211106232532992usize);
  }
  [1]

  $ ruxt malloc_zero.rs
  Compiling... done in <time>
  Out of bounds at malloc_zero.rs:15:13-19, witnessed by:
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
  Out of bounds at realloc_grow.rs:12:8-21, witnessed by:
  #[test]
  fn witness() {
      crate::bad();
  }
  [1]
  $ ruxt realloc_stale.rs
  Compiling... done in <time>
  Use after free at realloc_stale.rs:13:8-14, witnessed by:
  #[test]
  fn witness() {
      crate::stale();
  }
  [1]
  $ ruxt realloc_zero.rs
  Compiling... done in <time>
  Invalid allocation, wrong size or align provided at realloc_zero.rs:11:16-29, witnessed by:
  #[test]
  fn witness() {
      crate::resize(0usize);
  }
  [1]
  $ ruxt realloc_failed.rs
  Compiling... done in <time>
  Memory leak in realloc_failed::grow, witnessed by:
  #[test]
  fn witness() {
      crate::grow(211106232532992usize);
  }
  [1]
