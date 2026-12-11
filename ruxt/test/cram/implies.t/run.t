A summary implies another when its heap holds the same values in parts, e.g.
after the borrow of a field: no implication check fails
  $ ruxt field_borrow.rs --stats stats.json
  Compiling... done in <time>
  No type unsoundness found!
  $ grep -c implication-give-up stats.json
  0
  [1]
  $ ruxt unsafe_cell.rs --stats stats.json
  Compiling... done in <time>
  No type unsoundness found!
  $ grep -c implication-give-up stats.json
  0
  [1]
  $ ruxt uninit.rs --stats stats.json
  Compiling... done in <time>
  No type unsoundness found!
  $ grep -c implication-give-up stats.json
  0
  [1]

The values are still compared
  $ ruxt different.rs
  Compiling... done in <time>
  Null dereference at different.rs:19:21-53, witnessed by:
  #[test]
  fn witness() {
      let mut v4 = crate::Cell::new();
      crate::Cell::set(&mut v4);
      crate::Cell::check(&v4);
  }
  [1]
