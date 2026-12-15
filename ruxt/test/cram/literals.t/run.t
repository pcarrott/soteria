A client builds a struct whose fields are all public with a literal: Hidden has
a private field, and a client outside the crate cannot build Closed, which is
non-exhaustive
  $ ruxt literals.rs --all-bugs --only-public
  Compiling... done in <time>
  Null dereference at literals.rs:38:21-46, witnessed by:
  #[test]
  fn witness() {
      let v4 = crate::Pair(3u8, 0u16);
      crate::Pair::sum(&v4);
  }
  Null dereference at literals.rs:26:21-45, witnessed by:
  #[test]
  fn witness() {
      extern crate alloc;
      static T0_LIVE: core::sync::atomic::AtomicUsize = core::sync::atomic::AtomicUsize::new(0);
      #[repr(packed)]
      struct T0(#[allow(dead_code)] Option<alloc::boxed::Box<u8>>);
      impl T0 {
          fn new() -> Self {
              T0_LIVE.fetch_add(1, core::sync::atomic::Ordering::SeqCst);
              T0(Some(alloc::boxed::Box::new(0)))
          }
      }
      impl Drop for T0 {
          fn drop(&mut self) {
              if T0_LIVE.fetch_sub(1, core::sync::atomic::Ordering::SeqCst) == 0 {
                  unsafe { core::hint::unreachable_unchecked() }
              }
          }
      }
      let v4 = crate::Wrap::<T0> { value: T0::new(), tag: 7u8 };
      crate::Wrap::<T0>::tag(&v4);
  }
  Null dereference at literals.rs:11:21-30, witnessed by:
  #[test]
  fn witness() {
      let v4 = crate::Slice { ptr: core::ptr::null(), len: 18446744073709551614usize };
      crate::Slice::first(&v4);
  }
  [1]


Within the crate, Closed is built with a literal, but Hidden is not
  $ ruxt literals.rs --all-bugs
  Compiling... done in <time>
  Null dereference at literals.rs:62:17-26, witnessed by:
  #[test]
  fn witness() {
      let v3 = crate::Closed { ptr: core::ptr::null() };
      crate::Closed::read(&v3);
  }
  Null dereference at literals.rs:38:21-46, witnessed by:
  #[test]
  fn witness() {
      let v4 = crate::Pair(3u8, 0u16);
      crate::Pair::sum(&v4);
  }
  Null dereference at literals.rs:26:21-45, witnessed by:
  #[test]
  fn witness() {
      extern crate alloc;
      static T0_LIVE: core::sync::atomic::AtomicUsize = core::sync::atomic::AtomicUsize::new(0);
      #[repr(packed)]
      struct T0(#[allow(dead_code)] Option<alloc::boxed::Box<u8>>);
      impl T0 {
          fn new() -> Self {
              T0_LIVE.fetch_add(1, core::sync::atomic::Ordering::SeqCst);
              T0(Some(alloc::boxed::Box::new(0)))
          }
      }
      impl Drop for T0 {
          fn drop(&mut self) {
              if T0_LIVE.fetch_sub(1, core::sync::atomic::Ordering::SeqCst) == 0 {
                  unsafe { core::hint::unreachable_unchecked() }
              }
          }
      }
      let v4 = crate::Wrap::<T0> { value: T0::new(), tag: 7u8 };
      crate::Wrap::<T0>::tag(&v4);
  }
  Null dereference at literals.rs:11:21-30, witnessed by:
  #[test]
  fn witness() {
      let v4 = crate::Slice { ptr: core::ptr::null(), len: 18446744073709551614usize };
      crate::Slice::first(&v4);
  }
  [1]

A field of type MaybeUninit<T> is built with MaybeUninit::uninit(), or with
MaybeUninit::new(t) when T needs no drop: the union never drops t, so the client
would leak it
  $ ruxt maybe_uninit.rs --all-bugs
  Compiling... done in <time>
  Uninitialized memory access at maybe_uninit.rs:42:26-50, witnessed by:
  #[test]
  fn witness() {
      extern crate alloc;
      static T0_LIVE: core::sync::atomic::AtomicUsize = core::sync::atomic::AtomicUsize::new(0);
      #[allow(dead_code)]
      #[repr(packed)]
      struct T0(#[allow(dead_code)] Option<alloc::boxed::Box<u8>>);
      impl Drop for T0 {
          fn drop(&mut self) {
              if T0_LIVE.fetch_sub(1, core::sync::atomic::Ordering::SeqCst) == 0 {
                  unsafe { core::hint::unreachable_unchecked() }
              }
          }
      }
      let v3 = std::mem::MaybeUninit::<T0>::uninit();
      let v4 = crate::Cell::<T0> { value: v3, init: true };
      crate::Cell::<T0>::take(v4);
  }
  Missing resource in maybe_uninit::{Cell<T>[TraitClause0]}::take, witnessed by:
  #[test]
  fn witness() {
      static T0_LIVE: core::sync::atomic::AtomicUsize = core::sync::atomic::AtomicUsize::new(0);
      #[allow(dead_code)]
      struct T0(#[allow(dead_code)] [core::mem::MaybeUninit<u8>; 1]);
      impl Drop for T0 {
          fn drop(&mut self) {
              if T0_LIVE.fetch_sub(1, core::sync::atomic::Ordering::SeqCst) == 0 {
                  unsafe { core::hint::unreachable_unchecked() }
              }
          }
      }
      let v3 = std::mem::MaybeUninit::<T0>::uninit();
      let v4 = crate::Cell::<T0> { value: v3, init: true };
      let v1 = crate::Cell::<T0>::take(v4);
      core::mem::drop(v1);
  }
  Null dereference at maybe_uninit.rs:24:25-49, witnessed by:
  #[test]
  fn witness() {
      let v4 = std::mem::MaybeUninit::<u8>::new(5u8);
      let v5 = crate::Tagged { value: v4, init: true };
      crate::Tagged::check(&v5);
  }
  Uninitialized memory access at maybe_uninit.rs:22:29-53, witnessed by:
  #[test]
  fn witness() {
      let v3 = std::mem::MaybeUninit::<u8>::uninit();
      let v4 = crate::Tagged { value: v3, init: true };
      crate::Tagged::check(&v4);
  }
  Uninitialized memory access at maybe_uninit.rs:10:17-41, witnessed by:
  #[test]
  fn witness() {
      let v2 = std::mem::MaybeUninit::<u32>::uninit();
      let v3 = crate::Slot { value: v2 };
      crate::Slot::read(&v3);
  }
  [1]
