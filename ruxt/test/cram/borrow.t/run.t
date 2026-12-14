References returned within other types borrow from the argument
  $ ruxt returned.rs
  Compiling... done in <time>
  No type unsoundness found!

A value behind a reference argument may borrow from another argument
  $ ruxt lender.rs
  Compiling... done in <time>
  No type unsoundness found!

We still learn from the values that cannot borrow from the arguments
  $ ruxt other_arg.rs
  Compiling... done in <time>
  UB: undefined behaviour trap reached at other_arg.rs:18:17-51, witnessed by:
  #[test]
  fn witness() {
      let v4 = {
          let v3;
          let v4 = {
              let mut v2;
              let v4 = {
                  let mut v4;
                  v2 = crate::none();
                  v3 = 0u32;
                  v4 = crate::flag();
                  crate::link(&mut v2, &v3, &mut v4);
                  v4
              };
              v4
          };
          v4
      };
      crate::check(v4);
  }
  [1]

  $ ruxt unrelated.rs
  Compiling... done in <time>
  UB: undefined behaviour trap reached at unrelated.rs:16:17-51, witnessed by:
  #[test]
  fn witness() {
      let v3 = {
          let v2;
          v2 = crate::new();
          let v3 = crate::rewrap(&v2);
          v3
      };
      crate::check(v3);
  }
  [1]

Values that borrow from each other also borrow from themselves
  $ ruxt cycle.rs
  Compiling... done in <time>
  No type unsoundness found!

Returned values that may borrow are still dropped and checked for leaks
  $ ruxt ret_leak.rs
  Compiling... done in <time>
  Memory leak in ret_leak::mk, witnessed by:
  #[test]
  fn witness() {
      {
          let mut v2;
          v2 = crate::none();
          crate::mk(&mut v2);
      }
  }
  [1]

Values that borrow from themselves are forgotten when their drop uses them
  $ ruxt self_drop.rs
  Compiling... done in <time>
  No type unsoundness found!

Values that borrow from themselves are forgotten when their drop cannot be run
  $ ruxt self_unknown_drop.rs
  Compiling... done in <time>
  Null dereference at self_unknown_drop.rs:15:13-21, witnessed by:
  #[test]
  fn witness() {
      let mut v2 = crate::new();
      crate::set(&mut v2);
  }
  [1]

Values that borrow from themselves and cannot be dropped are wrapped in
ManuallyDrop in the block around the call
  $ ruxt self_manually_drop.rs
  Compiling... done in <time>
  UB: undefined behaviour trap reached at self_manually_drop.rs:29:17-51, witnessed by:
  #[test]
  fn witness() {
      let mut v3 = {
          let mut v2;
          let v3 = {
              let mut v3;
              v2 = core::mem::ManuallyDrop::new(crate::new());
              v3 = crate::flag();
              crate::set(&mut *v2, &mut v3);
              v3
          };
          v3
      };
      crate::check(&mut v3);
  }
  [1]

  $ ruxt self_manually_drop_shared.rs
  Compiling... done in <time>
  UB: undefined behaviour trap reached at self_manually_drop_shared.rs:27:17-51, witnessed by:
  #[test]
  fn witness() {
      let mut v3 = {
          let v2;
          let v3 = {
              let mut v3;
              v2 = core::mem::ManuallyDrop::new(crate::new());
              v3 = crate::flag();
              crate::set(&*v2, &mut v3);
              v3
          };
          v3
      };
      crate::check(&mut v3);
  }
  [1]

  $ ruxt self_manually_drop_mixed.rs
  Compiling... done in <time>
  Use after free at self_manually_drop_mixed.rs:15:17-44, witnessed by:
  #[test]
  fn witness() {
      {
          let mut v8;
          {
              let mut v4;
              v4 = core::mem::ManuallyDrop::new(crate::new());
              v8 = crate::enew();
              crate::set(&mut *v4, &mut v8);
          }
      }
  }
  [1]

Values that borrow from themselves are dropped at the end of a block around the
call, when their drop does not use their lifetimes
  $ ruxt self_glue.rs
  Compiling... done in <time>
  Use after free at self_glue.rs:9:17-44, witnessed by:
  #[test]
  fn witness() {
      {
          let mut v4;
          v4 = crate::new();
          crate::set(&mut v4);
      }
  }
  [1]

  $ ruxt self_glue_mut.rs
  Compiling... done in <time>
  Use after free at self_glue_mut.rs:8:17-44, witnessed by:
  #[test]
  fn witness() {
      {
          let mut v4;
          v4 = {
              let mut v4;
              v4 = crate::new();
              crate::touch(&mut v4);
              v4
          };
          crate::set(&mut v4);
      }
  }
  [1]

Values forgotten after the call may borrow from the values dropped at the end of
the block
  $ ruxt self_forgotten.rs
  Compiling... done in <time>
  UB: undefined behaviour trap reached at self_forgotten.rs:33:17-51, witnessed by:
  #[test]
  fn witness() {
      let mut v3 = {
          let mut v2;
          let v3 = {
              let mut v3;
              v2 = crate::new();
              v3 = crate::flag();
              let v4 = crate::get(&mut v2, &mut v3);
              core::mem::forget(v4);
              v3
          };
          v3
      };
      crate::check(&mut v3);
  }
  [1]

Values that borrow from themselves cannot have their components moved out
  $ ruxt self_tuple.rs
  Compiling... done in <time>
  No type unsoundness found!

Drop impls do not use the lifetimes in the arguments they mark #[may_dangle]
  $ ruxt may_dangle.rs
  Compiling... done in <time>
  Use after free at may_dangle.rs:11:17-44, witnessed by:
  #[test]
  fn witness() {
      {
          let mut v4;
          v4 = crate::new();
          crate::set(&mut v4);
      }
  }
  [1]

The arguments marked #[may_dangle] are found when the impl lists its parameters
in another order
  $ ruxt may_dangle_reorder.rs
  Compiling... done in <time>
  Use after free at may_dangle_reorder.rs:13:17-44, witnessed by:
  #[test]
  fn witness() {
      {
          let mut v4;
          v4 = crate::new();
          crate::set(&mut v4);
      }
  }
  [1]

  $ ruxt may_dangle_reorder_other.rs
  Compiling... done in <time>
  No type unsoundness found!

The arguments marked #[may_dangle] are found when the impl is generated by a
macro, as may_dangle.rs
  $ ruxt may_dangle_macro.rs
  Compiling... done in <time>
  Use after free at may_dangle_macro.rs:17:0-17, witnessed by:
  #[test]
  fn witness() {
      {
          let mut v4;
          v4 = crate::new();
          crate::set(&mut v4);
      }
  }
  [1]

Values that borrow from themselves do not prevent learning from other arguments
  $ ruxt self_lender.rs
  Compiling... done in <time>
  UB: undefined behaviour trap reached at self_lender.rs:18:17-51, witnessed by:
  #[test]
  fn witness() {
      let v3 = {
          let mut v2;
          let v3 = {
              let mut v3;
              v2 = crate::none();
              v3 = crate::flag();
              crate::link(&mut v2, &mut v3);
              v3
          };
          v3
      };
      crate::check(v3);
  }
  [1]

References to references point to places holding references
  $ ruxt ref_ref.rs
  Compiling... done in <time>
  UB: undefined behaviour trap reached at ref_ref.rs:14:17-51, witnessed by:
  #[test]
  fn witness() {
      let v2 = {
          let mut v2;
          {
              let mut v3;
              v2 = crate::flag();
              v3 = &mut v2;
              crate::set(&mut v3);
          }
          v2
      };
      crate::check(v2);
  }
  [1]

  $ ruxt ref_ref_ref.rs
  Compiling... done in <time>
  UB: undefined behaviour trap reached at ref_ref_ref.rs:10:17-51, witnessed by:
  #[test]
  fn witness() {
      let v2 = crate::flag();
      let v4 = &v2;
      let v6 = &v4;
      crate::check(&v6);
  }
  [1]

Values written behind mutable reference outputs point to places that outlive
the lender
  $ ruxt written.rs
  Compiling... done in <time>
  UB: undefined behaviour trap reached at written.rs:10:21-55, witnessed by:
  #[test]
  fn witness() {
      let v5;
      {
          let mut v3;
          v3 = crate::new();
          let v1 = crate::r_mut(&mut v3);
          v5 = 4294967294u32;
          let _v8 = core::mem::replace(v1, &v5);
      }
  }
  [1]

  $ ruxt written_alive.rs
  Compiling... done in <time>
  No type unsoundness found!

Values written behind mutable reference outputs that borrow from themselves are
dropped at the end of a block of their own, or wrapped in ManuallyDrop there
  $ ruxt written_self.rs
  Compiling... done in <time>
  Memory leak in written_self::get, witnessed by:
  #[test]
  fn witness() {
      {
          let v14;
          {
              let mut v2;
              v2 = crate::new();
              let v1 = crate::get(&mut v2);
              v14 = crate::d();
              let _v16 = core::mem::replace(v1, &v14);
          }
      }
  }
  [1]

  $ ruxt written_forget.rs
  Compiling... done in <time>
  Memory leak in written_forget::get, witnessed by:
  #[test]
  fn witness() {
      {
          let v14;
          {
              let mut v2;
              v2 = crate::new();
              let v1 = crate::get(&mut v2);
              v14 = core::mem::ManuallyDrop::new(crate::d());
              let _v16 = core::mem::replace(v1, &*v14);
          }
      }
  }
  [1]

The place of a reference argument ends before the places it outlives, in a
block of its own
  $ ruxt dangling_place.rs
  Compiling... done in <time>
  Use after free at dangling_place.rs:24:21-62, witnessed by:
  #[test]
  fn witness() {
      {
          let mut v2;
          {
              let mut v4;
              v2 = crate::list();
              v4 = crate::node();
              crate::List::prepend(&mut v2, &mut v4);
          }
      }
  }
  [1]
