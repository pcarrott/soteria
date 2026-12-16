A client reads a public field of a Copy type through a shared reference
  $ ruxt fields.rs --all-bugs
  Compiling... done in <time>
  Null dereference at fields.rs:9:21-45, witnessed by:
  #[test]
  fn witness() {
      let v3 = {
          let v2;
          v2 = crate::Holder::new();
          let v3 = (&v2).idx;
          v3
      };
      crate::Idx::check(v3);
  }
  [1]
