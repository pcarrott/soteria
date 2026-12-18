Test RUXt with summaries specialised to the types that calls need
  $ ruxt value.rs
  Compiling... done in <time>
  UB: undefined behaviour trap reached at value.rs:17:17-51, witnessed by:
  #[test]
  fn witness() {
      let v3 = crate::flag(true);
      let v4 = crate::hold::<crate::Flag>(v3);
      crate::check(v4);
  }
  [1]
  $ ruxt twice.rs
  Compiling... done in <time>
  UB: undefined behaviour trap reached at twice.rs:18:17-51, witnessed by:
  #[test]
  fn witness() {
      let v4 = crate::flag(true);
      let v5 = crate::flag(true);
      let v6 = crate::twice::<crate::Flag>(v4, v5);
      crate::check(v6);
  }
  [1]
  $ ruxt nested.rs
  Compiling... done in <time>
  UB: undefined behaviour trap reached at nested.rs:10:13-47, witnessed by:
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
      let v5 = crate::hold::<T0>(T0::new());
      let v6 = crate::hold::<crate::Holder<T0>>(v5);
      crate::boom::<T0>(v6);
  }
  [1]
  $ ruxt sound.rs
  Compiling... done in <time>
  No type unsoundness found!
  $ ruxt consumed.rs
  Compiling... done in <time>
  No type unsoundness found!
  $ ruxt bomb.rs
  Compiling... done in <time>
  No type unsoundness found!
  $ ruxt niche.rs
  Compiling... done in <time>
  No type unsoundness found!
  $ ruxt same.rs
  Compiling... done in <time>
  No type unsoundness found!
  $ ruxt aligned.rs
  Compiling... done in <time>
  No type unsoundness found!
  $ ruxt misaligned.rs
  Compiling... done in <time>
  No type unsoundness found!
A type that pins two type variables is specialised to in a single pass
  $ ruxt pair.rs --pass-fuel 1
  Compiling... done in <time>
  UB: undefined behaviour trap reached at pair.rs:24:17-51, witnessed by:
  #[test]
  fn witness() {
      let v4 = crate::flag(true);
      let v5 = crate::count(3u8);
      let v6 = crate::pair::<crate::Flag, crate::Count>(v4, v5);
      crate::check(v6);
  }
  [1]
