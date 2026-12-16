A summary implies another when its heap holds the same values in parts, e.g.
after the borrow of a field: no implication check fails
  $ ruxt field_borrow.rs --stats stats.json
  Compiling... done in <time>
  No type unsoundness found!
  $ grep -c implication-give-up stats.json
  0
  [1]
  $ ruxt unsafe_cell.rs --stats stats.json
  Compiling... done in <time>
  No type unsoundness found!
  $ grep -c implication-give-up stats.json
  0
  [1]
  $ ruxt uninit.rs --stats stats.json
  Compiling... done in <time>
  No type unsoundness found!
  $ grep -c implication-give-up stats.json
  0
  [1]

The values are still compared
  $ ruxt different.rs
  Compiling... done in <time>
  Null dereference at different.rs:19:21-53, witnessed by:
  #[test]
  fn witness() {
      let v4 = {
          let mut v4;
          v4 = crate::Cell::new();
          crate::Cell::set(&mut v4);
          v4
      };
      crate::Cell::check(&v4);
  }
  [1]

A summary keeps the structure of a value holding a union of a type variable
  $ ruxt union_tvar.rs --all-bugs
  Compiling... done in <time>
  Memory leak in union_tvar::new, witnessed by:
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
      crate::new::<T0>(T0::new());
  }
  Null dereference at union_tvar.rs:18:13-35, witnessed by:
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
      let v4 = crate::new::<T0>(T0::new());
      crate::next::<T0>(&v4);
  }
  Memory leak in assignment to union_tvar::Node::data, witnessed by:
  #[test]
  fn witness() {
      extern crate alloc;
      static T0_LIVE: core::sync::atomic::AtomicUsize = core::sync::atomic::AtomicUsize::new(0);
      #[repr(packed)]
      struct T0(#[allow(dead_code)] Option<alloc::boxed::Box<u8>>, #[allow(dead_code)] [core::mem::MaybeUninit<u8>; 733]);
      impl T0 {
          fn new() -> Self {
              T0_LIVE.fetch_add(1, core::sync::atomic::Ordering::SeqCst);
              T0(Some(alloc::boxed::Box::new(0)), [core::mem::MaybeUninit::uninit(); 733])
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
      let v4 = {
          let mut v4;
          v4 = crate::new::<T0>(T0::new());
          let v6 = std::mem::MaybeUninit::<T0>::uninit();
          (&mut v4).data = v6;
          v4
      };
      {
          static KEEP: core::sync::atomic::AtomicPtr<()> = core::sync::atomic::AtomicPtr::new(core::ptr::null_mut());
          KEEP.store(alloc::boxed::Box::into_raw(alloc::boxed::Box::new(v4)) as *mut (), core::sync::atomic::Ordering::SeqCst);
      }
  }
  Memory leak in assignment to union_tvar::Node::next, witnessed by:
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
      {
          let mut v4;
          v4 = crate::new::<T0>(T0::new());
          (&mut v4).next = core::ptr::null_mut();
      }
  }
  Memory leak in union_tvar::Node::next, witnessed by:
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
      let v1 = {
          let v4;
          v4 = crate::new::<T0>(T0::new());
          let v1 = (&v4).next;
          v1
      };
      {
          static KEEP: core::sync::atomic::AtomicPtr<()> = core::sync::atomic::AtomicPtr::new(core::ptr::null_mut());
          KEEP.store(alloc::boxed::Box::into_raw(alloc::boxed::Box::new(v1)) as *mut (), core::sync::atomic::Ordering::SeqCst);
      }
  }
  [1]
  $ ruxt union_enum.rs --all-bugs
  Compiling... done in <time>
  Memory leak in union_enum::new, witnessed by:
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
      crate::new::<T0>(T0::new());
  }
  Null dereference at union_enum.rs:18:13-35, witnessed by:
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
      let v4 = crate::new::<T0>(T0::new());
      crate::next::<T0>(&v4);
  }
  Memory leak in assignment to union_enum::Node::next, witnessed by:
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
      {
          let mut v4;
          v4 = crate::new::<T0>(T0::new());
          (&mut v4).next = core::ptr::null_mut();
      }
  }
  Memory leak in union_enum::Node::next, witnessed by:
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
      let v1 = {
          let v4;
          v4 = crate::new::<T0>(T0::new());
          let v1 = (&v4).next;
          v1
      };
      {
          static KEEP: core::sync::atomic::AtomicPtr<()> = core::sync::atomic::AtomicPtr::new(core::ptr::null_mut());
          KEEP.store(alloc::boxed::Box::into_raw(alloc::boxed::Box::new(v1)) as *mut (), core::sync::atomic::Ordering::SeqCst);
      }
  }
  [1]

Implications check unions of a type variable part by part, as the solver cannot
encode them
  $ ruxt union_parts.rs --all-bugs
  Compiling... done in <time>
  Memory leak in union_parts::new_node, witnessed by:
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
      crate::new_node::<T0>(T0::new());
  }
  Memory leak in union_parts::{Node<T>[TraitClause0]}::insert_after, witnessed by:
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
      let v4 = {
          let mut v4;
          {
              let mut v8;
              v4 = crate::new_node::<T0>(T0::new());
              v8 = crate::new_node::<T0>(T0::new());
              crate::Node::<T0>::insert_after(&mut v4, &mut v8);
          }
          v4
      };
      {
          static KEEP: core::sync::atomic::AtomicPtr<()> = core::sync::atomic::AtomicPtr::new(core::ptr::null_mut());
          KEEP.store(alloc::boxed::Box::into_raw(alloc::boxed::Box::new(v4)) as *mut (), core::sync::atomic::Ordering::SeqCst);
      }
  }
  Memory leak in assignment to union_parts::Node::data, witnessed by:
  #[test]
  fn witness() {
      extern crate alloc;
      static T0_LIVE: core::sync::atomic::AtomicUsize = core::sync::atomic::AtomicUsize::new(0);
      #[repr(packed)]
      struct T0(#[allow(dead_code)] Option<alloc::boxed::Box<u8>>, #[allow(dead_code)] [core::mem::MaybeUninit<u8>; 733]);
      impl T0 {
          fn new() -> Self {
              T0_LIVE.fetch_add(1, core::sync::atomic::Ordering::SeqCst);
              T0(Some(alloc::boxed::Box::new(0)), [core::mem::MaybeUninit::uninit(); 733])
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
      let v4 = {
          let mut v4;
          v4 = crate::new_node::<T0>(T0::new());
          let v6 = std::mem::MaybeUninit::<T0>::uninit();
          (&mut v4).data = v6;
          v4
      };
      {
          static KEEP: core::sync::atomic::AtomicPtr<()> = core::sync::atomic::AtomicPtr::new(core::ptr::null_mut());
          KEEP.store(alloc::boxed::Box::into_raw(alloc::boxed::Box::new(v4)) as *mut (), core::sync::atomic::Ordering::SeqCst);
      }
  }
  Memory leak in assignment to union_parts::Node::next, witnessed by:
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
      {
          let mut v4;
          v4 = crate::new_node::<T0>(T0::new());
          (&mut v4).next = core::ptr::null_mut();
      }
  }
  Memory leak in union_parts::Node::next, witnessed by:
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
      let v1 = {
          let v4;
          v4 = crate::new_node::<T0>(T0::new());
          let v1 = (&v4).next;
          v1
      };
      {
          static KEEP: core::sync::atomic::AtomicPtr<()> = core::sync::atomic::AtomicPtr::new(core::ptr::null_mut());
          KEEP.store(alloc::boxed::Box::into_raw(alloc::boxed::Box::new(v1)) as *mut (), core::sync::atomic::Ordering::SeqCst);
      }
  }
  [1]

A part of a value that implications cannot learn stays tied to it by an
equation in the summary
  $ ruxt square.rs --all-bugs
  Compiling... done in <time>
  Null dereference at square.rs:21:21-43, witnessed by:
  #[test]
  fn witness() {
      let v4 = crate::new(2u16);
      crate::W::four(&v4);
  }
  [1]

Implications learn a capacity from a size that it multiplies, so the summaries
of a map stop growing
  $ ruxt emap_keys.rs --all-bugs --pass-fuel 3 --solver-rlimit 200000
  Compiling... done in <time>
  Invalid allocation, wrong size or align provided at emap_keys.rs:33:22-35, witnessed by:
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
      impl core::clone::Clone for T0 {
          fn clone(&self) -> Self {
              unreachable!()
          }
      }
      crate::Map::<T0>::with_capacity_none(0usize);
  }
  Memory leak in emap_keys::{emap_keys::Map<V>[TraitClause1]}::insert, witnessed by:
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
      impl core::clone::Clone for T0 {
          fn clone(&self) -> Self {
              unreachable!()
          }
      }
      struct Live;
      impl Drop for Live {
          fn drop(&mut self) {
              assert_eq!(T0_LIVE.load(core::sync::atomic::Ordering::SeqCst), 0, "a T0 is leaked");
          }
      }
      let _live = Live;
      {
          let mut v5;
          v5 = crate::Map::<T0>::with_capacity(1usize);
          crate::Map::<T0>::insert(&mut v5, 0usize, T0::new());
      }
  }
  Memory leak in emap_keys::{emap_keys::Map<V>[TraitClause1]}::keys, witnessed by:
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
      impl core::clone::Clone for T0 {
          fn clone(&self) -> Self {
              unreachable!()
          }
      }
      struct Live;
      impl Drop for Live {
          fn drop(&mut self) {
              assert_eq!(T0_LIVE.load(core::sync::atomic::Ordering::SeqCst), 0, "a T0 is leaked");
          }
      }
      let _live = Live;
      let v1 = {
          let mut v7;
          v7 = {
              let mut v7;
              v7 = crate::Map::<T0>::with_capacity_none(1usize);
              crate::Map::<T0>::insert(&mut v7, 0usize, T0::new());
              v7
          };
          let v1 = crate::Map::<T0>::keys(&v7);
          v1
      };
      {
          static KEEP: core::sync::atomic::AtomicPtr<()> = core::sync::atomic::AtomicPtr::new(core::ptr::null_mut());
          KEEP.store(alloc::boxed::Box::into_raw(alloc::boxed::Box::new(v1)) as *mut (), core::sync::atomic::Ordering::SeqCst);
      }
  }
  Memory leak in emap_keys::{emap_keys::Map<V>[TraitClause1]}::remove, witnessed by:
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
      impl core::clone::Clone for T0 {
          fn clone(&self) -> Self {
              unreachable!()
          }
      }
      struct Live;
      impl Drop for Live {
          fn drop(&mut self) {
              assert_eq!(T0_LIVE.load(core::sync::atomic::Ordering::SeqCst), 0, "a T0 is leaked");
          }
      }
      let _live = Live;
      let v7 = {
          let mut v7;
          v7 = {
              let mut v7;
              v7 = crate::Map::<T0>::with_capacity_none(1usize);
              crate::Map::<T0>::insert(&mut v7, 0usize, T0::new());
              v7
          };
          crate::Map::<T0>::remove(&mut v7, 0usize);
          v7
      };
      {
          static KEEP: core::sync::atomic::AtomicPtr<()> = core::sync::atomic::AtomicPtr::new(core::ptr::null_mut());
          KEEP.store(alloc::boxed::Box::into_raw(alloc::boxed::Box::new(v7)) as *mut (), core::sync::atomic::Ordering::SeqCst);
      }
  }
  Memory leak in emap_keys::{emap_keys::Map<V>[TraitClause1]}::assert_boundaries, witnessed by:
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
      impl core::clone::Clone for T0 {
          fn clone(&self) -> Self {
              unreachable!()
          }
      }
      struct Live;
      impl Drop for Live {
          fn drop(&mut self) {
              assert_eq!(T0_LIVE.load(core::sync::atomic::Ordering::SeqCst), 0, "a T0 is leaked");
          }
      }
      let _live = Live;
      {
          let mut v7;
          v7 = {
              let mut v7;
              v7 = crate::Map::<T0>::with_capacity_none(1usize);
              crate::Map::<T0>::insert(&mut v7, 0usize, T0::new());
              v7
          };
          crate::Map::<T0>::assert_boundaries(&v7, 0usize);
      }
  }
  Memory leak in emap_keys::{emap_keys::Map<V>[TraitClause1]}::capacity, witnessed by:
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
      impl core::clone::Clone for T0 {
          fn clone(&self) -> Self {
              unreachable!()
          }
      }
      struct Live;
      impl Drop for Live {
          fn drop(&mut self) {
              assert_eq!(T0_LIVE.load(core::sync::atomic::Ordering::SeqCst), 0, "a T0 is leaked");
          }
      }
      let _live = Live;
      let v1 = {
          let mut v7;
          v7 = {
              let mut v7;
              v7 = crate::Map::<T0>::with_capacity_none(1usize);
              crate::Map::<T0>::insert(&mut v7, 0usize, T0::new());
              v7
          };
          let v1 = crate::Map::<T0>::capacity(&v7);
          v1
      };
      {
          static KEEP: core::sync::atomic::AtomicPtr<()> = core::sync::atomic::AtomicPtr::new(core::ptr::null_mut());
          KEEP.store(alloc::boxed::Box::into_raw(alloc::boxed::Box::new(v1)) as *mut (), core::sync::atomic::Ordering::SeqCst);
      }
  }
  Use after free at emap_keys.rs:72:31-65, witnessed by:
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
      impl core::clone::Clone for T0 {
          fn clone(&self) -> Self {
              unreachable!()
          }
      }
      let mut v9 = {
          let mut v6;
          v6 = {
              let mut v6;
              v6 = crate::Map::<T0>::with_capacity_none(1usize);
              crate::Map::<T0>::insert(&mut v6, 0usize, T0::new());
              v6
          };
          let v9 = crate::Map::<T0>::keys(&v6);
          v9
      };
      <crate::Keys<T0> as std::iter::Iterator>::next(&mut v9);
  }
  [1]

Unions of different blocks are not learned from one another, so neither summary
implies the other: an uninitialised byte and an initialised one are both kept
  $ ruxt union_blocks.rs --all-bugs
  Compiling... done in <time>
  Uninitialized memory access at union_blocks.rs:16:20-40, witnessed by:
  #[test]
  fn witness() {
      let v2 = crate::uninit();
      crate::Byte::check(&v2);
  }
  Null dereference at union_blocks.rs:17:21-45, witnessed by:
  #[test]
  fn witness() {
      let v2 = crate::init();
      crate::Byte::check(&v2);
  }
  [1]
