Test RUXt with opaque summaries of type variables
  $ ruxt renaming.rs
  Compiling... done in <time>
  Null dereference at renaming.rs:20:8-28, witnessed by:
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
      static T1_LIVE: core::sync::atomic::AtomicUsize = core::sync::atomic::AtomicUsize::new(0);
      #[repr(packed)]
      struct T1(#[allow(dead_code)] Option<alloc::boxed::Box<u8>>);
      impl T1 {
          fn new() -> Self {
              T1_LIVE.fetch_add(1, core::sync::atomic::Ordering::SeqCst);
              T1(Some(alloc::boxed::Box::new(0)))
          }
      }
      impl Drop for T1 {
          fn drop(&mut self) {
              if T1_LIVE.fetch_sub(1, core::sync::atomic::Ordering::SeqCst) == 0 {
                  unsafe { core::hint::unreachable_unchecked() }
              }
          }
      }
      let v6 = crate::pair::<T1, T0>(T1::new(), T0::new());
      crate::boom::<T0, T1>(v6);
  }
  [1]
  $ ruxt same_var.rs
  Compiling... done in <time>
  No type unsoundness found!
  $ ruxt same_var_bug.rs
  Compiling... done in <time>
  Null dereference at same_var_bug.rs:19:8-28, witnessed by:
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
      let v5 = crate::same::<T0>(T0::new(), T0::new());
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
  Missing resource in use_after_free::read_after_free, witnessed by:
  #[test]
  fn witness() {
      static T0_LIVE: core::sync::atomic::AtomicUsize = core::sync::atomic::AtomicUsize::new(0);
      struct T0;
      impl T0 {
          fn new() -> Self {
              T0_LIVE.fetch_add(1, core::sync::atomic::Ordering::SeqCst);
              T0
          }
      }
      impl Drop for T0 {
          fn drop(&mut self) {
              if T0_LIVE.fetch_sub(1, core::sync::atomic::Ordering::SeqCst) == 0 {
                  unsafe { core::hint::unreachable_unchecked() }
              }
          }
      }
      let v4 = crate::new::<T0>(T0::new());
      let v1 = crate::read_after_free::<T0>(v4);
      core::mem::drop(v1);
  }
  [1]
  $ ruxt default_method.rs --ignore-leaks
  Compiling... done in <time>
  No type unsoundness found!
  $ ruxt double_drop.rs
  Compiling... done in <time>
  Missing resource in double_drop::double_drop, witnessed by:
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
      crate::double_drop::<T0>(T0::new());
  }
  [1]
  $ ruxt undropped.rs
  Compiling... done in <time>
  Memory leak in undropped::forget, witnessed by:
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
      struct Live;
      impl Drop for Live {
          fn drop(&mut self) {
              assert_eq!(T0_LIVE.load(core::sync::atomic::Ordering::SeqCst), 0, "a T0 is leaked");
          }
      }
      let _live = Live;
      crate::forget::<T0>(T0::new());
  }
  [1]
  $ ruxt small_leak.rs
  Compiling... done in <time>
  Memory leak in small_leak::forget, witnessed by:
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
      struct Live;
      impl Drop for Live {
          fn drop(&mut self) {
              assert_eq!(T0_LIVE.load(core::sync::atomic::Ordering::SeqCst), 0, "a T0 is leaked");
          }
      }
      let _live = Live;
      crate::forget::<T0>(T0::new());
  }
  [1]
  $ ruxt dropped_once.rs
  Compiling... done in <time>
  No type unsoundness found!
  $ ruxt balanced.rs
  Compiling... done in <time>
  Missing resource in balanced::balanced, witnessed by:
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
      crate::balanced::<T0>(T0::new(), T0::new());
  }
  [1]
  $ ruxt freed.rs
  Compiling... done in <time>
  Memory leak in freed::new, witnessed by:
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
      struct Live;
      impl Drop for Live {
          fn drop(&mut self) {
              assert_eq!(T0_LIVE.load(core::sync::atomic::Ordering::SeqCst), 1, "a T0 is leaked");
          }
      }
      let _live = Live;
      let v1 = crate::new::<T0>(T0::new(), T0::new());
      {
          static KEEP: core::sync::atomic::AtomicPtr<()> = core::sync::atomic::AtomicPtr::new(core::ptr::null_mut());
          KEEP.store(alloc::boxed::Box::into_raw(alloc::boxed::Box::new(v1)) as *mut (), core::sync::atomic::Ordering::SeqCst);
      }
  }
  [1]
  $ ruxt overwritten.rs
  Compiling... done in <time>
  Memory leak in overwritten::new, witnessed by:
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
      struct Live;
      impl Drop for Live {
          fn drop(&mut self) {
              assert_eq!(T0_LIVE.load(core::sync::atomic::Ordering::SeqCst), 1, "a T0 is leaked");
          }
      }
      let _live = Live;
      let v1 = crate::new::<T0>(T0::new(), T0::new());
      {
          static KEEP: core::sync::atomic::AtomicPtr<()> = core::sync::atomic::AtomicPtr::new(core::ptr::null_mut());
          KEEP.store(alloc::boxed::Box::into_raw(alloc::boxed::Box::new(v1)) as *mut (), core::sync::atomic::Ordering::SeqCst);
      }
  }
  [1]
  $ ruxt forgotten.rs
  Compiling... done in <time>
  Memory leak in forgotten::new, witnessed by:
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
      struct Live;
      impl Drop for Live {
          fn drop(&mut self) {
              assert_eq!(T0_LIVE.load(core::sync::atomic::Ordering::SeqCst), 1, "a T0 is leaked");
          }
      }
      let _live = Live;
      let v1 = crate::new::<T0>(T0::new(), T0::new());
      {
          static KEEP: core::sync::atomic::AtomicPtr<()> = core::sync::atomic::AtomicPtr::new(core::ptr::null_mut());
          KEEP.store(alloc::boxed::Box::into_raw(alloc::boxed::Box::new(v1)) as *mut (), core::sync::atomic::Ordering::SeqCst);
      }
  }
  [1]
  $ ruxt sized_leak.rs
  Compiling... done in <time>
  Memory leak in sized_leak::new, witnessed by:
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
      struct Live;
      impl Drop for Live {
          fn drop(&mut self) {
              assert_eq!(T0_LIVE.load(core::sync::atomic::Ordering::SeqCst), 1, "a T0 is leaked");
          }
      }
      let _live = Live;
      let v1 = crate::new::<T0>(T0::new(), T0::new());
      {
          static KEEP: core::sync::atomic::AtomicPtr<()> = core::sync::atomic::AtomicPtr::new(core::ptr::null_mut());
          KEEP.store(alloc::boxed::Box::into_raw(alloc::boxed::Box::new(v1)) as *mut (), core::sync::atomic::Ordering::SeqCst);
      }
  }
  [1]
  $ ruxt chain.rs
  Compiling... done in <time>
  No type unsoundness found!
  $ ruxt witness_arg.rs
  Compiling... done in <time>
  Null dereference at witness_arg.rs:10:17-49, witnessed by:
  #[test]
  fn witness() {
      let v4 = crate::mk(4u32, 8u32);
      crate::check(&v4);
  }
  [1]
