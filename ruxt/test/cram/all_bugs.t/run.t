By default, the analysis stops at the first bug
  $ ruxt bugs.rs
  Compiling... done in <time>
  Uninitialized memory access at bugs.rs:17:13-28, witnessed by:
  #[test]
  fn witness() {
      crate::uninit();
  }
  [1]
With --all-bugs, every bug is reported once for its location in the crate:
the read past the end in [past_end] is reached from [first] and [second], but
is reported once
  $ ruxt bugs.rs --all-bugs
  Compiling... done in <time>
  Uninitialized memory access at bugs.rs:17:13-28, witnessed by:
  #[test]
  fn witness() {
      crate::uninit();
  }
  Dangling pointer at bugs.rs:4:14-31, witnessed by:
  #[test]
  fn witness() {
      crate::second(true);
  }
  [1]
