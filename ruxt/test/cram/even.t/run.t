Test RUXt in even example
  $ ruxt unsafe_public.rs --only-public
  Compiling... done in <time>
  Found type unsoundness, witnessed by:
  #[test]
  fn witness() {
      let mut v4 = crate::new(-1i32);
      crate::succ(&mut v4);
      crate::noop(v4);
  }
  [1]

  $ ruxt safe_private.rs
  Compiling... done in <time>
  No type unsoundness found!

  $ ruxt safe_public.rs
  Compiling... done in <time>
  Found type unsoundness, witnessed by:
  #[test]
  fn witness() {
      let mut v4 = crate::new(-1i32);
      crate::succ(&mut v4);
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
  Found type unsoundness, witnessed by:
  #[test]
  fn witness() {
      let mut v4 = crate::new(-1i32);
      crate::inner::succ(&mut v4);
      crate::noop(v4);
  }
  [1]
