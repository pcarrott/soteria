Zeroing a value aborts for the types that zeros are invalid for, and gives the
values of the others, as for type variables
  $ ruxt reference.rs
  Compiling... done in <time>
  No type unsoundness found!
  $ ruxt tvar.rs
  Compiling... done in <time>
  Found type unsoundness, witnessed by:
  #[test]
  fn witness() {
      extern crate alloc;
      #[allow(dead_code)]
      #[repr(packed)]
      struct T0(#[allow(dead_code)] Option<alloc::boxed::Box<u8>>);
      crate::after_zeroed::<T0>();
  }
  [1]
