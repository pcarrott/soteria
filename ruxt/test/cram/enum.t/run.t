The field of a variant that a value does not hold is left unevaluated
  $ ruxt variant_field.rs
  Compiling... done in <time>
  Found memory leak, witnessed by:
  #[test]
  fn witness() {
      extern crate alloc;
      static T0_LIVE: core::sync::atomic::AtomicUsize = core::sync::atomic::AtomicUsize::new(0);
      #[allow(dead_code)]
      #[repr(packed)]
      struct T0(#[allow(dead_code)] Option<alloc::boxed::Box<u8>>, #[allow(dead_code)] [core::mem::MaybeUninit<u8>; 314]);
      impl Drop for T0 {
          fn drop(&mut self) {
              if T0_LIVE.fetch_sub(1, core::sync::atomic::Ordering::SeqCst) == 0 {
                  unsafe { core::hint::unreachable_unchecked() }
              }
          }
      }
      let mut v3 = crate::SmallVec::<T0>::new();
      crate::SmallVec::<T0>::reserve(&mut v3, 7usize);
      core::mem::drop(v3);
  }
  [1]
