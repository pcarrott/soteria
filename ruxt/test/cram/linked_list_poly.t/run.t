Test RUXt in the standard library's LinkedList
  $ ruxt linked_list.rs --only-public --pass-fuel 1
  Compiling... done in <time>
  No type unsoundness found!

  $ ruxt linked_list.rs --only-public --pass-fuel 2
  Compiling... done in <time>
  Found type unsoundness, witnessed by:
  #[test]
  fn witness() {
      struct T0;
      let mut v5 = crate::LinkedList::<T0>::new();
      <crate::LinkedList<T0> as std::iter::Extend<T0>>::extend_one(&mut v5, T0);
      crate::LinkedList::<T0>::cycle(&mut v5);
      core::mem::drop(v5);
  }
  [1]
