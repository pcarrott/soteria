Memory leaks are reported separately from type unsoundness
  $ ruxt leak.rs
  Compiling... done in <time>
  Memory leak in leak::f, witnessed by:
  #[test]
  fn witness() {
      crate::f();
  }
  [1]

  $ ruxt leak.rs --ignore-leaks
  Compiling... done in <time>
  No type unsoundness found!

Types without drop glue are dropped from their structure
  $ ruxt no_leak.rs
  Compiling... done in <time>
  No type unsoundness found!

Types of other crates may free their contents in a `Drop` impl we do not have
  $ ruxt foreign.rs
  Compiling... done in <time>
  No type unsoundness found!

These leak, as nothing frees the block
  $ ruxt raw_ptr.rs
  Compiling... done in <time>
  Memory leak in raw_ptr::new, witnessed by:
  #[test]
  fn witness() {
      crate::new(0i32);
  }
  [1]
  $ ruxt non_null.rs
  Compiling... done in <time>
  Memory leak in non_null::new, witnessed by:
  #[test]
  fn witness() {
      crate::new(0i32);
  }
  [1]
  $ ruxt manually_drop.rs
  Compiling... done in <time>
  Memory leak in manually_drop::new, witnessed by:
  #[test]
  fn witness() {
      crate::new(0i32);
  }
  [1]
  $ ruxt noop_drop.rs
  Compiling... done in <time>
  Memory leak in noop_drop::new, witnessed by:
  #[test]
  fn witness() {
      let v1 = crate::new(0i32);
      core::mem::drop(v1);
  }
  [1]

Dropping from the structure still finds errors
  $ ruxt aliased_boxes.rs
  Compiling... done in <time>
  Use after free in aliased_boxes::new, witnessed by:
  #[test]
  fn witness() {
      let v1 = crate::new(0i32);
      core::mem::drop(v1);
  }
  [1]

A leak is still found next to a type of another crate
  $ ruxt foreign_leak.rs
  Compiling... done in <time>
  Memory leak in foreign_leak::new, witnessed by:
  #[test]
  fn witness() {
      extern crate alloc;
      let v1 = crate::new(0i32);
      {
          static KEEP: core::sync::atomic::AtomicPtr<()> = core::sync::atomic::AtomicPtr::new(core::ptr::null_mut());
          KEEP.store(alloc::boxed::Box::into_raw(alloc::boxed::Box::new(v1)) as *mut (), core::sync::atomic::Ordering::SeqCst);
      }
  }
  [1]

Values of types of another crate without a Drop impl are dropped from their
structure, even when they hold raw pointers
  $ ruxt raw_in_std.rs
  Compiling... done in <time>
  Memory leak in raw_in_std::new, witnessed by:
  #[test]
  fn witness() {
      crate::new(0i32);
  }
  [1]

The contents of a box are dropped before the box is freed
  $ ruxt box_contents.rs
  Compiling... done in <time>
  No type unsoundness found!

Values whose drop cannot be run are forgotten
  $ ruxt forgotten.rs
  Compiling... done in <time>
  Memory leak in forgotten::leak, witnessed by:
  #[test]
  fn witness() {
      extern crate alloc;
      let v2 = {
          let v2;
          v2 = crate::new();
          crate::leak(&v2);
          v2
      };
      {
          static KEEP: core::sync::atomic::AtomicPtr<()> = core::sync::atomic::AtomicPtr::new(core::ptr::null_mut());
          KEEP.store(alloc::boxed::Box::into_raw(alloc::boxed::Box::new(v2)) as *mut (), core::sync::atomic::Ordering::SeqCst);
      }
  }
  [1]

Values of a type variable held by a forgotten value are forgotten with it
  $ ruxt forgotten_opaque.rs
  Compiling... done in <time>
  No type unsoundness found!
  $ ruxt forgotten_opaque_zst.rs
  Compiling... done in <time>
  No type unsoundness found!
  $ ruxt forgotten_opaque_leak.rs
  Compiling... done in <time>
  Memory leak in forgotten_opaque_leak::{forgotten_opaque_leak::Cell<T>[TraitClause0]}::new, witnessed by:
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
      struct Live;
      impl Drop for Live {
          fn drop(&mut self) {
              assert_eq!(T0_LIVE.load(core::sync::atomic::Ordering::SeqCst), 1, "a T0 is leaked");
          }
      }
      let _live = Live;
      let v1 = crate::Cell::<T0>::new(T0::new(), T0::new());
      {
          static KEEP: core::sync::atomic::AtomicPtr<()> = core::sync::atomic::AtomicPtr::new(core::ptr::null_mut());
          KEEP.store(alloc::boxed::Box::into_raw(alloc::boxed::Box::new(v1)) as *mut (), core::sync::atomic::Ordering::SeqCst);
      }
  }
  [1]

A leak of a type variable is witnessable next to a value whose type mentions
it
  $ ruxt beside_adt.rs
  Compiling... done in <time>
  Memory leak in beside_adt::{S<T>[TraitClause0]}::clear, witnessed by:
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
      struct Live;
      impl Drop for Live {
          fn drop(&mut self) {
              assert_eq!(T0_LIVE.load(core::sync::atomic::Ordering::SeqCst), 0, "a T0 is leaked");
          }
      }
      let _live = Live;
      let v6 = crate::S::<T0>::new(T0::new());
      let v1 = crate::S::<T0>::clear(v6);
      {
          static KEEP: core::sync::atomic::AtomicPtr<()> = core::sync::atomic::AtomicPtr::new(core::ptr::null_mut());
          KEEP.store(alloc::boxed::Box::into_raw(alloc::boxed::Box::new(v1)) as *mut (), core::sync::atomic::Ordering::SeqCst);
      }
  }
  [1]

Values replaced behind returned mutable references are forgotten when their
drop cannot be run
  $ ruxt forgotten_write.rs
  Compiling... done in <time>
  Null dereference at forgotten_write.rs:24:17-25, witnessed by:
  #[test]
  fn witness() {
      let mut v2 = {
          let mut v2;
          v2 = crate::new();
          let v5 = crate::f(&mut v2);
          let v4 = crate::empty();
          let v3 = core::mem::replace(v5, v4);
          core::mem::forget(v3);
          v2
      };
      crate::set(&mut v2);
  }
  [1]

Forgotten values do not keep the places they borrow borrowed
  $ ruxt forgotten_borrow.rs
  Compiling... done in <time>
  UB: undefined behaviour trap reached at forgotten_borrow.rs:17:17-51, witnessed by:
  #[test]
  fn witness() {
      let mut v2 = {
          let v2;
          v2 = crate::zero();
          let v3 = crate::new(&v2);
          core::mem::forget(v3);
          v2
      };
      crate::check(&mut v2);
  }
  [1]

Reads through returned references are safe code: a copy for Copy values, and a
retag otherwise
  $ ruxt read_copy.rs
  Compiling... done in <time>
  Memory leak in read_copy::get_p, witnessed by:
  #[test]
  fn witness() {
      extern crate alloc;
      let v3 = {
          let v3;
          v3 = crate::new(0i32);
          let v1 = crate::get_p(&v3);
          let _v15 = *v1;
          v3
      };
      {
          static KEEP: core::sync::atomic::AtomicPtr<()> = core::sync::atomic::AtomicPtr::new(core::ptr::null_mut());
          KEEP.store(alloc::boxed::Box::into_raw(alloc::boxed::Box::new(v3)) as *mut (), core::sync::atomic::Ordering::SeqCst);
      }
  }
  [1]
  $ ruxt read_ref.rs
  Compiling... done in <time>
  Memory leak in read_ref::get, witnessed by:
  #[test]
  fn witness() {
      extern crate alloc;
      let v5 = {
          let v5;
          v5 = crate::new(0i32);
          let v1 = crate::get(&v5);
          core::hint::black_box(v1);
          v5
      };
      {
          static KEEP: core::sync::atomic::AtomicPtr<()> = core::sync::atomic::AtomicPtr::new(core::ptr::null_mut());
          KEEP.store(alloc::boxed::Box::into_raw(alloc::boxed::Box::new(v5)) as *mut (), core::sync::atomic::Ordering::SeqCst);
      }
  }
  [1]

Writes through returned mutable references replace the old value
  $ ruxt write.rs
  Compiling... done in <time>
  Memory leak in write::get, witnessed by:
  #[test]
  fn witness() {
      extern crate alloc;
      let v6 = {
          let mut v6;
          v6 = crate::new();
          let v1 = crate::get(&mut v6);
          let v19 = crate::mk();
          let v20 = core::mem::replace(v1, v19);
          core::mem::drop(v20);
          v6
      };
      {
          static KEEP: core::sync::atomic::AtomicPtr<()> = core::sync::atomic::AtomicPtr::new(core::ptr::null_mut());
          KEEP.store(alloc::boxed::Box::into_raw(alloc::boxed::Box::new(v6)) as *mut (), core::sync::atomic::Ordering::SeqCst);
      }
  }
  [1]

Queries over many distinct allocations answer within the solver timeout
  $ ruxt beside_rc_box.rs --solver-timeout 50
  Compiling... done in <time>
  Memory leak in beside_rc_box::{beside_rc_box::Cell}::new, witnessed by:
  #[test]
  fn witness() {
      extern crate alloc;
      let v1 = crate::Cell::new(0u8, 0u8);
      {
          static KEEP: core::sync::atomic::AtomicPtr<()> = core::sync::atomic::AtomicPtr::new(core::ptr::null_mut());
          KEEP.store(alloc::boxed::Box::into_raw(alloc::boxed::Box::new(v1)) as *mut (), core::sync::atomic::Ordering::SeqCst);
      }
  }
  [1]

The value learned on a leaking path is kept, not dropped, by the witness
  $ ruxt kept.rs
  Compiling... done in <time>
  Memory leak in kept::{List}::prepend, witnessed by:
  #[test]
  fn witness() {
      extern crate alloc;
      let v2 = {
          let mut v2;
          {
              let mut v7;
              v2 = crate::list();
              v7 = crate::node(0u8);
              crate::List::prepend(&mut v2, &mut v7);
          }
          v2
      };
      {
          static KEEP: core::sync::atomic::AtomicPtr<()> = core::sync::atomic::AtomicPtr::new(core::ptr::null_mut());
          KEEP.store(alloc::boxed::Box::into_raw(alloc::boxed::Box::new(v2)) as *mut (), core::sync::atomic::Ordering::SeqCst);
      }
  }
  Use after free at kept.rs:42:21-62, witnessed by:
  #[test]
  fn witness() {
      {
          let mut v2;
          {
              let mut v7;
              v2 = crate::list();
              v7 = crate::node(0u8);
              crate::List::prepend(&mut v2, &mut v7);
          }
      }
  }
  [1]
