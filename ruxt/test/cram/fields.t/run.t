A client reads a public field of a Copy type through a shared reference, and
assigns a public field through a mutable reference, which drops its old value
in place
  $ ruxt fields.rs --all-bugs
  Compiling... done in <time>
  Null dereference at fields.rs:41:21-45, witnessed by:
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
  Use after free at fields.rs:31:17-26, witnessed by:
  #[test]
  fn witness() {
      let v6 = {
          let mut v6;
          v6 = crate::Owner::new();
          (&mut v6).b = Box::new(0u8);
          v6
      };
      crate::Owner::read(&v6);
  }
  Out of bounds at fields.rs:14:17-50, witnessed by:
  #[test]
  fn witness() {
      let v5 = {
          let mut v5;
          v5 = crate::Buf::new();
          (&mut v5).len = 4usize;
          v5
      };
      crate::Buf::last(&v5);
  }
  Dangling pointer at fields.rs:14:18-50, witnessed by:
  #[test]
  fn witness() {
      let v5 = {
          let mut v5;
          v5 = crate::Buf::new();
          (&mut v5).len = 6usize;
          v5
      };
      crate::Buf::last(&v5);
  }
  [1]
