The bytes of a type variable may be uninitialised, so reading them at another
type is UB, unless that type allows uninitialised bytes
  $ ruxt as_byte.rs
  Compiling... done in <time>
  Uninitialized memory access at as_byte.rs:6:17-40, witnessed by:
  #[test]
  fn witness() {
      static T0_LIVE: core::sync::atomic::AtomicUsize = core::sync::atomic::AtomicUsize::new(0);
      struct T0(#[allow(dead_code)] [core::mem::MaybeUninit<u8>; 1]);
      impl T0 {
          fn new() -> Self {
              T0_LIVE.fetch_add(1, core::sync::atomic::Ordering::SeqCst);
              T0([core::mem::MaybeUninit::uninit(); 1])
          }
      }
      impl Drop for T0 {
          fn drop(&mut self) {
              if T0_LIVE.fetch_sub(1, core::sync::atomic::Ordering::SeqCst) == 0 {
                  unsafe { core::hint::unreachable_unchecked() }
              }
          }
      }
      crate::as_byte::<T0>(T0::new());
  }
  [1]
  $ ruxt wrapped.rs
  Compiling... done in <time>
  Uninitialized memory access at wrapped.rs:8:17-50, witnessed by:
  #[test]
  fn witness() {
      static T0_LIVE: core::sync::atomic::AtomicUsize = core::sync::atomic::AtomicUsize::new(0);
      struct T0(#[allow(dead_code)] [core::mem::MaybeUninit<u8>; 1]);
      impl T0 {
          fn new() -> Self {
              T0_LIVE.fetch_add(1, core::sync::atomic::Ordering::SeqCst);
              T0([core::mem::MaybeUninit::uninit(); 1])
          }
      }
      impl Drop for T0 {
          fn drop(&mut self) {
              if T0_LIVE.fetch_sub(1, core::sync::atomic::Ordering::SeqCst) == 0 {
                  unsafe { core::hint::unreachable_unchecked() }
              }
          }
      }
      crate::wrapped::<T0>(T0::new());
  }
  [1]
  $ ruxt partial.rs
  Compiling... done in <time>
  Uninitialized memory access at partial.rs:7:17-40, witnessed by:
  #[test]
  fn witness() {
      static T0_LIVE: core::sync::atomic::AtomicUsize = core::sync::atomic::AtomicUsize::new(0);
      struct T0(#[allow(dead_code)] [core::mem::MaybeUninit<u8>; 2]);
      impl T0 {
          fn new() -> Self {
              T0_LIVE.fetch_add(1, core::sync::atomic::Ordering::SeqCst);
              T0([core::mem::MaybeUninit::uninit(); 2])
          }
      }
      impl Drop for T0 {
          fn drop(&mut self) {
              if T0_LIVE.fetch_sub(1, core::sync::atomic::Ordering::SeqCst) == 0 {
                  unsafe { core::hint::unreachable_unchecked() }
              }
          }
      }
      crate::partial::<T0>(T0::new());
  }
  [1]
  $ ruxt partial_wrapped.rs
  Compiling... done in <time>
  Uninitialized memory access at partial_wrapped.rs:8:17-55, witnessed by:
  #[test]
  fn witness() {
      static T0_LIVE: core::sync::atomic::AtomicUsize = core::sync::atomic::AtomicUsize::new(0);
      struct T0(#[allow(dead_code)] [core::mem::MaybeUninit<u8>; 2]);
      impl T0 {
          fn new() -> Self {
              T0_LIVE.fetch_add(1, core::sync::atomic::Ordering::SeqCst);
              T0([core::mem::MaybeUninit::uninit(); 2])
          }
      }
      impl Drop for T0 {
          fn drop(&mut self) {
              if T0_LIVE.fetch_sub(1, core::sync::atomic::Ordering::SeqCst) == 0 {
                  unsafe { core::hint::unreachable_unchecked() }
              }
          }
      }
      crate::partial_wrapped::<T0>(T0::new());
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
  Null dereference at zeroed_partial.rs:8:31-65, witnessed by:
  #[test]
  fn witness() {
      static T0_LIVE: core::sync::atomic::AtomicUsize = core::sync::atomic::AtomicUsize::new(0);
      #[allow(dead_code)]
      struct T0(#[allow(dead_code)] [core::mem::MaybeUninit<u8>; 2]);
      impl Drop for T0 {
          fn drop(&mut self) {
              if T0_LIVE.fetch_sub(1, core::sync::atomic::Ordering::SeqCst) == 0 {
                  unsafe { core::hint::unreachable_unchecked() }
              }
          }
      }
      crate::zeroed_partial::<T0>();
  }
  [1]
  $ ruxt wrapped_zeroed.rs
  Compiling... done in <time>
  Null dereference at wrapped_zeroed.rs:9:21-53, witnessed by:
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
      crate::wrapped_zeroed::<T0>();
  }
  [1]

Bytes written at another type and read at a type variable make a value of it:
zero bytes are one for some of its instantiations, other bytes are given up
  $ ruxt from_zero.rs
  Compiling... done in <time>
  Missing resource in from_zero::from_zero, witnessed by:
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
      let v1 = crate::from_zero::<T0>();
      core::mem::drop(v1);
  }
  [1]
  $ ruxt from_nonzero.rs
  Compiling... done in <time>
  No type unsoundness found!
  $ ruxt from_zero_bytes.rs
  Compiling... done in <time>
  Missing resource in from_zero_bytes::from_zero_bytes, witnessed by:
  #[test]
  fn witness() {
      static T0_LIVE: core::sync::atomic::AtomicUsize = core::sync::atomic::AtomicUsize::new(0);
      #[allow(dead_code)]
      struct T0(#[allow(dead_code)] [core::mem::MaybeUninit<u8>; 2]);
      impl Drop for T0 {
          fn drop(&mut self) {
              if T0_LIVE.fetch_sub(1, core::sync::atomic::Ordering::SeqCst) == 0 {
                  unsafe { core::hint::unreachable_unchecked() }
              }
          }
      }
      let v1 = crate::from_zero_bytes::<T0>();
      core::mem::drop(v1);
  }
  [1]
  $ ruxt from_nonzero_bytes.rs
  Compiling... done in <time>
  No type unsoundness found!
