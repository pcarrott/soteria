Trait references to the clauses implied by impls are resolved once their
generic arguments are substituted
  $ ruxt pin_box.rs
  Compiling... done in <time>
  Found type unsoundness, witnessed by:
  #[test]
  fn witness() {
      use core::sync::atomic::{AtomicUsize, Ordering::SeqCst};
      static T0_LIVE: AtomicUsize = AtomicUsize::new(0);
      struct T0;
      impl T0 {
          fn new() -> Self {
              T0_LIVE.fetch_add(1, SeqCst);
              T0
          }
      }
      impl Drop for T0 {
          fn drop(&mut self) {
              if T0_LIVE.fetch_sub(1, SeqCst) == 0 {
                  unsafe { core::hint::unreachable_unchecked() }
              }
          }
      }
      let mut v7 = crate::new::<T0>(T0::new());
      crate::bad::<T0>(&mut v7);
  }
  [1]
  $ ruxt closures.rs
  Compiling... done in <time>
  Found type unsoundness, witnessed by:
  #[test]
  fn witness() {
      crate::bad(6usize);
  }
  [1]
  $ ruxt fnmut_as_fnonce.rs
  Compiling... done in <time>
  Found type unsoundness, witnessed by:
  #[test]
  fn witness() {
      crate::bad(9223372036854775808usize);
  }
  [1]
  $ ruxt range_loop.rs --step-fuel 500
  Compiling... done in <time>
  Found type unsoundness, witnessed by:
  #[test]
  fn witness() {
      crate::oob_after_loop(12usize);
  }
  [1]
