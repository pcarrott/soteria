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
      let mut v2 = crate::none();
      let v3 = 0u32;
      let mut v4 = crate::flag();
      crate::link(&mut v2, &v3, &mut v4);
      let _v5 = v2;
      let _v6 = v3;
      crate::check(v4);
  }
  [1]

  $ ruxt unrelated.rs
  Compiling... done in <time>
  UB: undefined behaviour trap reached at unrelated.rs:16:17-51, witnessed by:
  #[test]
  fn witness() {
      let v2 = crate::new();
      let v4 = crate::rewrap(&v2);
      let _v3 = v2;
      crate::check(v4);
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
      let mut v2 = crate::none();
      crate::mk(&mut v2);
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
      let v2 = crate::new();
      let mut v3 = crate::flag();
      let mut v3 = {
          let mut v2 = core::mem::ManuallyDrop::new(v2);
          crate::set(&mut *v2, &mut v3);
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
      let v2 = crate::new();
      let mut v3 = crate::flag();
      let mut v3 = {
          let v2 = core::mem::ManuallyDrop::new(v2);
          crate::set(&*v2, &mut v3);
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
      let v4 = crate::new();
      let v8 = crate::enew();
      {
          let mut v8 = v8;
          let mut v4 = core::mem::ManuallyDrop::new(v4);
          crate::set(&mut *v4, &mut v8);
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
      let v4 = crate::new();
      {
          let mut v4 = v4;
          crate::set(&mut v4);
      }
  }
  [1]

  $ ruxt self_glue_mut.rs
  Compiling... done in <time>
  Use after free at self_glue_mut.rs:8:17-44, witnessed by:
  #[test]
  fn witness() {
      let mut v4 = crate::new();
      crate::touch(&mut v4);
      {
          let mut v4 = v4;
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
      let v2 = crate::new();
      let mut v3 = crate::flag();
      let mut v3 = {
          let mut v2 = v2;
          let v4 = crate::get(&mut v2, &mut v3);
          core::mem::forget(v4);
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
      let v4 = crate::new();
      {
          let mut v4 = v4;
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
      let v4 = crate::new();
      {
          let mut v4 = v4;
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
      let v4 = crate::new();
      {
          let mut v4 = v4;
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
      let mut v2 = crate::none();
      let mut v3 = crate::flag();
      crate::link(&mut v2, &mut v3);
      crate::check(v3);
  }
  [1]

References to references point to places holding references
  $ ruxt ref_ref.rs
  Compiling... done in <time>
  UB: undefined behaviour trap reached at ref_ref.rs:14:17-51, witnessed by:
  #[test]
  fn witness() {
      let mut v2 = crate::flag();
      let mut v3 = &mut v2;
      crate::set(&mut v3);
      let _v4 = v3;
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
      let mut v3 = crate::new();
      let v1 = crate::r_mut(&mut v3);
      let v5 = 4294967294u32;
      let _v8 = core::mem::replace(v1, &v5);
      core::mem::drop(v3);
  }
  [1]

  $ ruxt written_alive.rs
  Compiling... done in <time>
  No type unsoundness found!
