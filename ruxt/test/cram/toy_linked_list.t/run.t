Test RUXt in toy_linked_list example
  $ ruxt safe_public.rs --only-public --pass-fuel 0
  Compiling... done in <time>
  No type unsoundness found!

  $ ruxt safe_public.rs --only-public --pass-fuel 1
  Compiling... done in <time>
  No type unsoundness found!

  $ ruxt safe_public.rs --only-public --pass-fuel 2
  Compiling... done in <time>
  Use after free at safe_public.rs:53:24-33, witnessed by:
  #[test]
  fn witness() {
      {
          let mut v4;
          v4 = {
              let mut v4;
              v4 = crate::LinkedList::new();
              crate::LinkedList::push_front(&mut v4);
              v4
          };
          crate::LinkedList::cycle(&mut v4);
      }
  }
  [1]

  $ ruxt safe_public.rs --only-public --pass-fuel 4
  Compiling... done in <time>
  Use after free at safe_public.rs:53:24-33, witnessed by:
  #[test]
  fn witness() {
      {
          let mut v4;
          v4 = {
              let mut v4;
              v4 = crate::LinkedList::new();
              crate::LinkedList::push_front(&mut v4);
              v4
          };
          crate::LinkedList::cycle(&mut v4);
      }
  }
  [1]
