Allocations of at most 1 GiB succeed, and those of more than 128 TiB fail; in
between, their outcome depends on the machine, and is not explored
  $ ruxt failed.rs
  Compiling... done in <time>
  Null dereference at failed.rs:9:16-22, witnessed by:
  #[test]
  fn witness() {
      crate::first(211106232532992usize);
  }
  [1]
  $ ruxt huge.rs
  Compiling... done in <time>
  No type unsoundness found!
  $ ruxt large.rs
  Compiling... done in <time>
  Uninitialized memory access at large.rs:6:17-28, witnessed by:
  #[test]
  fn witness() {
      crate::large(1000usize);
  }
  [1]

Allocations of a symbolic number of elements of a type variable answer within
the solver timeout
  $ ruxt array.rs --solver-timeout 50
  Compiling... done in <time>
  Invalid free at array.rs:10:17-55, witnessed by:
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
      let v1 = crate::Map::<T0>::with_capacity(0usize);
      core::mem::drop(v1);
  }
  [1]
