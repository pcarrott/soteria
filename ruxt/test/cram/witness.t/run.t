Witnesses instantiate the type variables of the functions that they call, with
the sizes that the path needs
  $ ruxt tvar_unused.rs
  Compiling... done in <time>
  Null dereference at tvar_unused.rs:11:17-38, witnessed by:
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
      let v3 = crate::new::<T0>(3usize);
      crate::write::<T0>(&v3);
  }
  [1]

  $ ruxt tvar_sized.rs
  Compiling... done in <time>
  Null dereference at tvar_sized.rs:11:17-38, witnessed by:
  #[test]
  fn witness() {
      static T0_LIVE: core::sync::atomic::AtomicUsize = core::sync::atomic::AtomicUsize::new(0);
      #[allow(dead_code)]
      struct T0(#[allow(dead_code)] [core::mem::MaybeUninit<u8>; 4]);
      impl Drop for T0 {
          fn drop(&mut self) {
              if T0_LIVE.fetch_sub(1, core::sync::atomic::Ordering::SeqCst) == 0 {
                  unsafe { core::hint::unreachable_unchecked() }
              }
          }
      }
      let v2 = crate::new::<T0>();
      crate::write::<T0>(&v2);
  }
  [1]

  $ ruxt tvar_padded.rs
  Compiling... done in <time>
  Memory leak in tvar_padded::leak, witnessed by:
  #[test]
  fn witness() {
      extern crate alloc;
      static T0_LIVE: core::sync::atomic::AtomicUsize = core::sync::atomic::AtomicUsize::new(0);
      #[repr(packed)]
      struct T0(#[allow(dead_code)] Option<alloc::boxed::Box<u8>>, #[allow(dead_code)] [core::mem::MaybeUninit<u8>; 4]);
      impl T0 {
          fn new() -> Self {
              T0_LIVE.fetch_add(1, core::sync::atomic::Ordering::SeqCst);
              T0(Some(alloc::boxed::Box::new(0)), [core::mem::MaybeUninit::uninit(); 4])
          }
      }
      impl Drop for T0 {
          fn drop(&mut self) {
              if T0_LIVE.fetch_sub(1, core::sync::atomic::Ordering::SeqCst) == 0 {
                  unsafe { core::hint::unreachable_unchecked() }
              }
          }
      }
      struct Live;
      impl Drop for Live {
          fn drop(&mut self) {
              assert_eq!(T0_LIVE.load(core::sync::atomic::Ordering::SeqCst), 0, "a T0 is leaked");
          }
      }
      let _live = Live;
      crate::leak::<T0>(T0::new());
  }
  [1]

  $ ruxt tvar_missing.rs
  Compiling... done in <time>
  Missing resource in tvar_missing::double_drop, witnessed by:
  #[test]
  fn witness() {
      extern crate alloc;
      static T0_LIVE: core::sync::atomic::AtomicUsize = core::sync::atomic::AtomicUsize::new(0);
      #[repr(packed)]
      struct T0(#[allow(dead_code)] Option<alloc::boxed::Box<u8>>, #[allow(dead_code)] [core::mem::MaybeUninit<u8>; 4]);
      impl T0 {
          fn new() -> Self {
              T0_LIVE.fetch_add(1, core::sync::atomic::Ordering::SeqCst);
              T0(Some(alloc::boxed::Box::new(0)), [core::mem::MaybeUninit::uninit(); 4])
          }
      }
      impl Drop for T0 {
          fn drop(&mut self) {
              if T0_LIVE.fetch_sub(1, core::sync::atomic::Ordering::SeqCst) == 0 {
                  unsafe { core::hint::unreachable_unchecked() }
              }
          }
      }
      crate::double_drop::<T0>(T0::new());
  }
  [1]

  $ ruxt model_untimed.rs
  Compiling... done in <time>
  Memory leak in model_untimed::{S}::new, witnessed by:
  #[test]
  fn witness() {
      extern crate alloc;
      let v1 = crate::S::new(0u8, 0u8);
      {
          static KEEP: core::sync::atomic::AtomicPtr<()> = core::sync::atomic::AtomicPtr::new(core::ptr::null_mut());
          KEEP.store(alloc::boxed::Box::into_raw(alloc::boxed::Box::new(v1)) as *mut (), core::sync::atomic::Ordering::SeqCst);
      }
  }
  [1]

Witnesses only name `core`, which `no_std` crates have too
  $ ruxt no_std.rs
  Compiling... done in <time>
  Null dereference at no_std.rs:11:17-28, witnessed by:
  #[test]
  fn witness() {
      let v1 = crate::new();
      core::mem::drop(v1);
  }
  [1]
