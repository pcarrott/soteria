Test RUXt in even example
  $ ruxt unsafe_public.rs --only-public
  Compiling... done in <time>
  Dangling pointer at unsafe_public.rs:30:14-27, witnessed by:
  #[test]
  fn witness() {
      let v4 = {
          let mut v4;
          v4 = crate::new(-738197505i32);
          crate::succ(&mut v4);
          v4
      };
      crate::noop(v4);
  }
  Out of bounds at unsafe_public.rs:30:13-35, witnessed by:
  #[test]
  fn witness() {
      let v4 = {
          let mut v4;
          v4 = crate::new(-1i32);
          crate::succ(&mut v4);
          v4
      };
      crate::noop(v4);
  }
  [1]

  $ ruxt safe_private.rs
  Compiling... done in <time>
  No type unsoundness found!

  $ ruxt safe_public.rs
  Compiling... done in <time>
  Dangling pointer at safe_public.rs:30:14-27, witnessed by:
  #[test]
  fn witness() {
      let v4 = {
          let mut v4;
          v4 = crate::new(-738197505i32);
          crate::succ(&mut v4);
          v4
      };
      crate::noop(v4);
  }
  Out of bounds at safe_public.rs:30:13-35, witnessed by:
  #[test]
  fn witness() {
      let v4 = {
          let mut v4;
          v4 = crate::new(-1i32);
          crate::succ(&mut v4);
          v4
      };
      crate::noop(v4);
  }
  [1]

  $ ruxt safe_public.rs --only-public
  Compiling... done in <time>
  No type unsoundness found!

  $ ruxt safe_pub_in_priv.rs --only-public
  Compiling... done in <time>
  No type unsoundness found!

  $ ruxt safe_reexported.rs --only-public
  Compiling... done in <time>
  Dangling pointer at safe_reexported.rs:38:14-27, witnessed by:
  #[test]
  fn witness() {
      let v4 = {
          let mut v4;
          v4 = crate::new(-738197505i32);
          crate::inner::succ(&mut v4);
          v4
      };
      crate::noop(v4);
  }
  Out of bounds at safe_reexported.rs:38:13-35, witnessed by:
  #[test]
  fn witness() {
      let v4 = {
          let mut v4;
          v4 = crate::new(-1i32);
          crate::inner::succ(&mut v4);
          v4
      };
      crate::noop(v4);
  }
  [1]
