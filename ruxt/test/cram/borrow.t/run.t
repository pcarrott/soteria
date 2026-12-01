References to references point to places holding references
  $ ruxt ref_ref.rs
  Compiling... done in <time>
  Found type unsoundness, witnessed by:
  #[test]
  fn witness() {
      let mut v2 = crate::flag();
      let mut v3 = &mut v2;
      crate::set(&mut v3);
      let _v4 = v3;
      crate::check(v2);
  }
  [1]

  $ ruxt ref_ref_ref.rs
  Compiling... done in <time>
  Found type unsoundness, witnessed by:
  #[test]
  fn witness() {
      let v2 = crate::flag();
      let v4 = &v2;
      let v6 = &v4;
      crate::check(&v6);
  }
  [1]
