The field of a variant that a value does not hold is left unevaluated
  $ ruxt variant_field.rs
  Compiling... done in <time>
  Found memory leak, witnessed by:
  #[test]
  fn witness() {
      extern crate alloc;
      #[allow(dead_code)]
      #[repr(packed)]
      struct T0(#[allow(dead_code)] Option<alloc::boxed::Box<u8>>, #[allow(dead_code)] [u8; 257]);
      let mut v3 = crate::SmallVec::<T0>::new();
      crate::SmallVec::<T0>::reserve(&mut v3, 1113usize);
      core::mem::drop(v3);
  }
  [1]
