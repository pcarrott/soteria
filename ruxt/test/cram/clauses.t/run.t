Trait references to the clauses implied by impls are resolved once their
generic arguments are substituted
  $ ruxt pin_box.rs
  Compiling... done in <time>
  Null dereference at pin_box.rs:19:13-25, witnessed by:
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
      let mut v7 = crate::new::<T0>(T0::new());
      crate::bad::<T0>(&mut v7);
  }
  [1]
  $ ruxt closures.rs
  Compiling... done in <time>
  Out of bounds at closures.rs:18:17-51, witnessed by:
  #[test]
  fn witness() {
      crate::bad(9223372036854775808usize);
  }
  Dangling pointer at closures.rs:18:33-50, witnessed by:
  #[test]
  fn witness() {
      crate::bad(13835058055282163712usize);
  }
  [1]
  $ ruxt fnmut_as_fnonce.rs
  Compiling... done in <time>
  Out of bounds at fnmut_as_fnonce.rs:14:13-47, witnessed by:
  #[test]
  fn witness() {
      crate::bad(3usize);
  }
  Dangling pointer at fnmut_as_fnonce.rs:14:29-46, witnessed by:
  #[test]
  fn witness() {
      crate::bad(4usize);
  }
  [1]
  $ ruxt range_loop.rs
  Compiling... done in <time>
  Out of bounds at range_loop.rs:10:13-26, witnessed by:
  #[test]
  fn witness() {
      crate::oob_after_loop(4usize);
  }
  Dangling pointer at range_loop.rs:10:14-22, witnessed by:
  #[test]
  fn witness() {
      crate::oob_after_loop(5usize);
  }
  [1]
  $ ruxt format.rs
  Compiling... done in <time>
  Null dereference at format.rs:7:13-15, witnessed by:
  #[test]
  fn witness() {
      crate::after_format(true);
  }
  [1]
Functions with trait bounds or const generics are skipped, and listed in the
statistics
  $ ruxt bounds.rs --stats stats.json
  Compiling... done in <time>
  No type unsoundness found!
  $ grep -o '"bounds::[a-z_]*: [^"]*"' stats.json
  "bounds::bad_clone: core::clone::Clone"
  "bounds::bad_array: const generics"
