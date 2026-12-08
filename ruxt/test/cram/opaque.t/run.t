Test RUXt with opaque summaries of type variables
  $ ruxt renaming.rs
  Compiling... done in <time>
  Found type unsoundness, witnessed by:
  #[test]
  fn witness() {
      extern crate alloc;
      #[repr(packed)]
      struct T0(#[allow(dead_code)] Option<alloc::boxed::Box<u8>>);
      #[repr(packed)]
      struct T1(#[allow(dead_code)] Option<alloc::boxed::Box<u8>>);
      let v6 = crate::pair::<T1, T0>(T1(Some(alloc::boxed::Box::new(0))), T0(Some(alloc::boxed::Box::new(0))));
      crate::boom::<T0, T1>(v6);
  }
  [1]
  $ ruxt same_var.rs
  Compiling... done in <time>
  No type unsoundness found!
  $ ruxt same_var_bug.rs
  Compiling... done in <time>
  Found type unsoundness, witnessed by:
  #[test]
  fn witness() {
      extern crate alloc;
      #[repr(packed)]
      struct T0(#[allow(dead_code)] Option<alloc::boxed::Box<u8>>);
      let v5 = crate::same::<T0>(T0(Some(alloc::boxed::Box::new(0))), T0(Some(alloc::boxed::Box::new(0))));
      crate::boom::<T0>(v5);
  }
  [1]
  $ ruxt heap.rs --pass-fuel 2
  Compiling... done in <time>
  No type unsoundness found!
  $ ruxt bounds.rs
  Compiling... done in <time>
  No type unsoundness found!
  $ ruxt from_raw.rs --ignore-leaks
  Compiling... done in <time>
  No type unsoundness found!
  $ ruxt use_after_free.rs --ignore-leaks
  Compiling... done in <time>
  Found type unsoundness, witnessed by:
  #[test]
  fn witness() {
      struct T0;
      let v4 = crate::new::<T0>(T0);
      let v1 = crate::read_after_free::<T0>(v4);
      core::mem::drop(v1);
  }
  [1]
  $ ruxt default_method.rs --ignore-leaks
  Compiling... done in <time>
  No type unsoundness found!
  $ ruxt double_drop.rs
  Compiling... done in <time>
  Found type unsoundness, witnessed by:
  #[test]
  fn witness() {
      struct T0;
      crate::double_drop::<T0>(T0);
  }
  [1]
  $ ruxt undropped.rs
  Compiling... done in <time>
  Found memory leak, witnessed by:
  #[test]
  fn witness() {
      extern crate alloc;
      #[repr(packed)]
      struct T0(#[allow(dead_code)] Option<alloc::boxed::Box<u8>>);
      crate::forget::<T0>(T0(Some(alloc::boxed::Box::new(0))));
  }
  [1]
  $ ruxt dropped_once.rs
  Compiling... done in <time>
  No type unsoundness found!
  $ ruxt balanced.rs
  Compiling... done in <time>
  Found type unsoundness, witnessed by:
  #[test]
  fn witness() {
      extern crate alloc;
      #[repr(packed)]
      struct T0(#[allow(dead_code)] Option<alloc::boxed::Box<u8>>);
      crate::balanced::<T0>(T0(Some(alloc::boxed::Box::new(0))), T0(Some(alloc::boxed::Box::new(0))));
  }
  [1]
  $ ruxt freed.rs
  Compiling... done in <time>
  Found memory leak, witnessed by:
  #[test]
  fn witness() {
      extern crate alloc;
      #[repr(packed)]
      struct T0(#[allow(dead_code)] Option<alloc::boxed::Box<u8>>);
      let v1 = crate::new::<T0>(T0(Some(alloc::boxed::Box::new(0))), T0(Some(alloc::boxed::Box::new(0))));
      core::mem::drop(v1);
  }
  [1]
  $ ruxt overwritten.rs
  Compiling... done in <time>
  Found memory leak, witnessed by:
  #[test]
  fn witness() {
      extern crate alloc;
      #[repr(packed)]
      struct T0(#[allow(dead_code)] Option<alloc::boxed::Box<u8>>);
      let v1 = crate::new::<T0>(T0(Some(alloc::boxed::Box::new(0))), T0(Some(alloc::boxed::Box::new(0))));
      core::mem::drop(v1);
  }
  [1]
  $ ruxt forgotten.rs
  Compiling... done in <time>
  Found memory leak, witnessed by:
  #[test]
  fn witness() {
      extern crate alloc;
      #[repr(packed)]
      struct T0(#[allow(dead_code)] Option<alloc::boxed::Box<u8>>);
      let v1 = crate::new::<T0>(T0(Some(alloc::boxed::Box::new(0))), T0(Some(alloc::boxed::Box::new(0))));
      core::mem::drop(v1);
  }
  [1]
  $ ruxt sized_leak.rs
  Compiling... done in <time>
  Found memory leak, witnessed by:
  #[test]
  fn witness() {
      extern crate alloc;
      #[repr(packed)]
      struct T0(#[allow(dead_code)] Option<alloc::boxed::Box<u8>>);
      let v1 = crate::new::<T0>(T0(Some(alloc::boxed::Box::new(0))), T0(Some(alloc::boxed::Box::new(0))));
      core::mem::drop(v1);
  }
  [1]
  $ ruxt chain.rs
  Compiling... done in <time>
  No type unsoundness found!
  $ ruxt witness_arg.rs
  Compiling... done in <time>
  Found type unsoundness, witnessed by:
  #[test]
  fn witness() {
      let v4 = crate::mk(4u32, 8u32);
      crate::check(&v4);
  }
  [1]
