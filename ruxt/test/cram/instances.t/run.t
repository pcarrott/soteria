Type variables bounded by an unsafe trait are instantiated with each impl of the
crate
  $ ruxt arr.rs
  Compiling... done in <time>
  Memory leak in arr::{V<A>[TraitClause0, TraitClause1]}::push, witnessed by:
  #[test]
  fn witness() {
      extern crate alloc;
      static T1_LIVE: core::sync::atomic::AtomicUsize = core::sync::atomic::AtomicUsize::new(0);
      struct T1(#[allow(dead_code)] [core::mem::MaybeUninit<u8>; 1]);
      impl T1 {
          fn new() -> Self {
              T1_LIVE.fetch_add(1, core::sync::atomic::Ordering::SeqCst);
              T1([core::mem::MaybeUninit::uninit(); 1])
          }
      }
      impl Drop for T1 {
          fn drop(&mut self) {
              if T1_LIVE.fetch_sub(1, core::sync::atomic::Ordering::SeqCst) == 0 {
                  unsafe { core::hint::unreachable_unchecked() }
              }
          }
      }
      struct Live;
      impl Drop for Live {
          fn drop(&mut self) {
              assert_eq!(T1_LIVE.load(core::sync::atomic::Ordering::SeqCst), 1, "a T1 is leaked");
          }
      }
      let _live = Live;
      let v4 = {
          let mut v4;
          v4 = {
              let mut v4;
              v4 = crate::V::<[T1; 1usize]>::new();
              crate::V::<[T1; 1usize]>::push(&mut v4, T1::new());
              v4
          };
          crate::V::<[T1; 1usize]>::push(&mut v4, T1::new());
          v4
      };
      {
          static KEEP: core::sync::atomic::AtomicPtr<()> = core::sync::atomic::AtomicPtr::new(core::ptr::null_mut());
          KEEP.store(alloc::boxed::Box::into_raw(alloc::boxed::Box::new(v4)) as *mut (), core::sync::atomic::Ordering::SeqCst);
      }
  }
  Out of bounds at arr.rs:31:17-80, witnessed by:
  #[test]
  fn witness() {
      extern crate alloc;
      static T1_LIVE: core::sync::atomic::AtomicUsize = core::sync::atomic::AtomicUsize::new(0);
      #[repr(packed)]
      struct T1(#[allow(dead_code)] Option<alloc::boxed::Box<u8>>, #[allow(dead_code)] [core::mem::MaybeUninit<u8>; 997]);
      impl T1 {
          fn new() -> Self {
              T1_LIVE.fetch_add(1, core::sync::atomic::Ordering::SeqCst);
              T1(Some(alloc::boxed::Box::new(0)), [core::mem::MaybeUninit::uninit(); 997])
          }
      }
      impl Drop for T1 {
          fn drop(&mut self) {
              if T1_LIVE.fetch_sub(1, core::sync::atomic::Ordering::SeqCst) == 0 {
                  unsafe { core::hint::unreachable_unchecked() }
              }
          }
      }
      let mut v4 = {
          let mut v4;
          v4 = crate::V::<[T1; 1usize]>::new();
          crate::V::<[T1; 1usize]>::push(&mut v4, T1::new());
          v4
      };
      crate::V::<[T1; 1usize]>::push(&mut v4, T1::new());
  }
  [1]

An instance out of budget stops, and is listed in the statistics
  $ ruxt arr.rs --instance-time 0 --stats stats.json
  Compiling... done in <time>
  No type unsoundness found!
  $ python3 -c "import json; print(*json.load(open('stats.json'))['ruxt.instances-out-of-budget'], sep='\n')"
  arr::{impl Array for [T; 1usize]}: time
  arr::{impl Array for [T; 2usize]}: time

The functions of an instance run on the summaries of the functions without
instances, even those found before the instance
  $ ruxt base_input.rs
  Compiling... done in <time>
  Out of bounds at base_input.rs:21:17-51, witnessed by:
  #[test]
  fn witness() {
      extern crate alloc;
      static T1_LIVE: core::sync::atomic::AtomicUsize = core::sync::atomic::AtomicUsize::new(0);
      #[allow(dead_code)]
      #[repr(packed)]
      struct T1(#[allow(dead_code)] Option<alloc::boxed::Box<u8>>);
      impl Drop for T1 {
          fn drop(&mut self) {
              if T1_LIVE.fetch_sub(1, core::sync::atomic::Ordering::SeqCst) == 0 {
                  unsafe { core::hint::unreachable_unchecked() }
              }
          }
      }
      let v3 = crate::Len::new(3usize);
      crate::V::<[T1; 1usize]>::peek(v3);
  }
  Dangling pointer at base_input.rs:21:18-51, witnessed by:
  #[test]
  fn witness() {
      extern crate alloc;
      static T1_LIVE: core::sync::atomic::AtomicUsize = core::sync::atomic::AtomicUsize::new(0);
      #[allow(dead_code)]
      #[repr(packed)]
      struct T1(#[allow(dead_code)] Option<alloc::boxed::Box<u8>>);
      impl Drop for T1 {
          fn drop(&mut self) {
              if T1_LIVE.fetch_sub(1, core::sync::atomic::Ordering::SeqCst) == 0 {
                  unsafe { core::hint::unreachable_unchecked() }
              }
          }
      }
      let v3 = crate::Len::new(4611686018427387904usize);
      crate::V::<[T1; 1usize]>::peek(v3);
  }
  [1]

Without an impl, the function is skipped
  $ ruxt no_impl.rs --stats stats.json
  Compiling... done in <time>
  No type unsoundness found!
  $ grep -o '"ruxt.skipped-fns":[^]]*]' stats.json
  "ruxt.skipped-fns":["no_impl::size: no_impl::Array"]
