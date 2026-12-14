The field of a variant that a value does not hold is left unevaluated
  $ ruxt variant_field.rs
  Compiling... done in <time>
  Memory leak in variant_field::{SmallVec<T>[TraitClause0]}::reserve, witnessed by:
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
      {
          let mut v3;
          v3 = crate::SmallVec::<T0>::new();
          crate::SmallVec::<T0>::reserve(&mut v3, 8usize);
      }
  }
  [1]
The type variables of the enums within a summary are renamed with the summary
  $ ruxt renamed_tvar.rs
  Compiling... done in <time>
  Null dereference at renamed_tvar.rs:16:17-48, witnessed by:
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
      static T65537_LIVE: core::sync::atomic::AtomicUsize = core::sync::atomic::AtomicUsize::new(0);
      struct T65537;
      impl T65537 {
          fn new() -> Self {
              T65537_LIVE.fetch_add(1, core::sync::atomic::Ordering::SeqCst);
              T65537
          }
      }
      impl Drop for T65537 {
          fn drop(&mut self) {
              if T65537_LIVE.fetch_sub(1, core::sync::atomic::Ordering::SeqCst) == 0 {
                  unsafe { core::hint::unreachable_unchecked() }
              }
          }
      }
      let v6 = crate::new::<T65537, T0>(T65537::new(), T0::new());
      crate::bad::<T0>(&v6);
  }
  [1]
