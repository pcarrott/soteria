The bytes of a type variable may be uninitialised, so reading them at another
type is UB, unless that type allows uninitialised bytes
  $ ruxt as_byte.rs
  Compiling... done in <time>
  Found type unsoundness, witnessed by:
  #[test]
  fn witness() {
      struct T0(#[allow(dead_code)] [core::mem::MaybeUninit<u8>; 1]);
      crate::as_byte::<T0>(T0([core::mem::MaybeUninit::uninit(); 1]));
  }
  [1]
  $ ruxt wrapped.rs
  Compiling... done in <time>
  Found type unsoundness, witnessed by:
  #[test]
  fn witness() {
      struct T0(#[allow(dead_code)] [core::mem::MaybeUninit<u8>; 1]);
      crate::wrapped::<T0>(T0([core::mem::MaybeUninit::uninit(); 1]));
  }
  [1]
  $ ruxt partial.rs
  Compiling... done in <time>
  Found type unsoundness, witnessed by:
  #[test]
  fn witness() {
      struct T0(#[allow(dead_code)] [core::mem::MaybeUninit<u8>; 2]);
      crate::partial::<T0>(T0([core::mem::MaybeUninit::uninit(); 2]));
  }
  [1]
  $ ruxt partial_wrapped.rs
  Compiling... done in <time>
  Found type unsoundness, witnessed by:
  #[test]
  fn witness() {
      struct T0(#[allow(dead_code)] [core::mem::MaybeUninit<u8>; 2]);
      crate::partial_wrapped::<T0>(T0([core::mem::MaybeUninit::uninit(); 2]));
  }
  [1]
  $ ruxt neighbours.rs
  Compiling... done in <time>
  No type unsoundness found!
  $ ruxt through_maybe_uninit.rs
  Compiling... done in <time>
  No type unsoundness found!

The bytes of a zeroed type variable are zeros
  $ ruxt zeroed.rs
  Compiling... done in <time>
  No type unsoundness found!
  $ ruxt zeroed_partial.rs
  Compiling... done in <time>
  Found type unsoundness, witnessed by:
  #[test]
  fn witness() {
      #[allow(dead_code)]
      struct T0(#[allow(dead_code)] [core::mem::MaybeUninit<u8>; 2]);
      crate::zeroed_partial::<T0>();
  }
  [1]
  $ ruxt wrapped_zeroed.rs
  Compiling... done in <time>
  Found type unsoundness, witnessed by:
  #[test]
  fn witness() {
      #[allow(dead_code)]
      struct T0(#[allow(dead_code)] [core::mem::MaybeUninit<u8>; 1]);
      crate::wrapped_zeroed::<T0>();
  }
  [1]
