Test RUXt in the standard library's LinkedList
  $ ruxt linked_list.rs --only-public --pass-fuel 1
  Compiling... done in <time>
  No type unsoundness found!

  $ ruxt linked_list.rs --only-public --pass-fuel 2
  Compiling... done in <time>
  Use after free at linked_list.rs:135:24-33, witnessed by:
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
      {
          let mut v5;
          v5 = {
              let mut v5;
              v5 = crate::LinkedList::<T0>::new();
              <crate::LinkedList<T0> as std::iter::Extend<T0>>::extend_one(&mut v5, T0::new());
              v5
          };
          crate::LinkedList::<T0>::cycle(&mut v5);
      }
  }
  [1]
