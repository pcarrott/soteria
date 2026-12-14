By default, the analysis stops at the first bug
  $ ruxt bugs.rs
  Compiling... done in <time>
  Uninitialized memory access at bugs.rs:17:13-28, witnessed by:
  #[test]
  fn witness() {
      crate::uninit();
  }
  [1]
With --all-bugs, every bug is reported once for its location in the crate:
the read past the end in [past_end] is reached from [first] and [second], but
is reported once
  $ ruxt bugs.rs --all-bugs
  Compiling... done in <time>
  Uninitialized memory access at bugs.rs:17:13-28, witnessed by:
  #[test]
  fn witness() {
      crate::uninit();
  }
  Dangling pointer at bugs.rs:4:14-31, witnessed by:
  #[test]
  fn witness() {
      crate::second(true);
  }
  [1]
A leak is reported, but the path goes on without what it leaked: the use after
free in [get] is only reached once the holder is dropped, which leaks its value
  $ ruxt past_leak.rs --all-bugs
  Compiling... done in <time>
  Memory leak in past_leak::{Holder<T>[TraitClause0]}::new, witnessed by:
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
      let v1 = crate::Holder::<T0>::new(T0::new());
      core::mem::drop(v1);
  }
  Memory leak in past_leak::{Holder<T>[TraitClause0]}::handle, witnessed by:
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
      let v1 = {
          let v6;
          v6 = crate::Holder::<T0>::new(T0::new());
          let v1 = crate::Holder::<T0>::handle(&v6);
          v1
      };
      {
          static KEEP: core::sync::atomic::AtomicPtr<()> = core::sync::atomic::AtomicPtr::new(core::ptr::null_mut());
          KEEP.store(alloc::boxed::Box::into_raw(alloc::boxed::Box::new(v1)) as *mut (), core::sync::atomic::Ordering::SeqCst);
      }
  }
  Use after free at past_leak.rs:34:17-26, witnessed by:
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
      let v7 = {
          let v6;
          v6 = crate::Holder::<T0>::new(T0::new());
          let v7 = crate::Holder::<T0>::handle(&v6);
          v7
      };
      crate::Handle::<T0>::get(&v7);
  }
  [1]
