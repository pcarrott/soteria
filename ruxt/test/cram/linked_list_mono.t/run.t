Test RUXt in a monomorphised version of the standard library's LinkedList
  $ ruxt linked_list.rs --only-public --pass-fuel 1
  Compiling... done in <time>
  No type unsoundness found!

  $ ruxt linked_list.rs --only-public --pass-fuel 2
  Compiling... done in <time>
  Use after free at linked_list.rs:131:24-33, witnessed by:
  #[test]
  fn witness() {
      {
          let mut v5;
          v5 = {
              let mut v5;
              {
                  let v4;
                  v5 = crate::LinkedList::new();
                  v4 = 0u32;
                  <crate::LinkedList as std::iter::Extend<&u32>>::extend_one(&mut v5, &v4);
              }
              v5
          };
          crate::LinkedList::cycle(&mut v5);
      }
  }
  [1]
