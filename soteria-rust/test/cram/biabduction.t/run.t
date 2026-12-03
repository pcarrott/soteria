  $ soteria-rust auto simple.rs
  Compiling... done in <time>
  
  error: found issues in <time>
  error: Panic: aha! in simple::half_manifest
      --> $TESTCASE_ROOT/simple.rs:15:8
   11 |  fn half_manifest() -> i32 {
      |  ------------------------ 1: Entry point
      .  
   15 |          panic!("aha!");
      |         ^^^^^^^^^^^^^^
      |         |
      |         Triggering operation
      |         2: Call trace
  
  error: Panic: attempt to divide `V|1|` by zero in simple::manifest
      --> $TESTCASE_ROOT/simple.rs:7:4
    5 |  fn manifest(x: i32) -> i32 {
      |  ------------------------- 1: Entry point
    6 |      let mut z = x;
    7 |      z /= z - x; // always a division by zero
      |     ^^^^^^^^^^ Triggering operation
  
  [1]

Test some bi-abduction with references.
  $ soteria-rust auto refs.rs
  Compiling... done in <time>
  
  error: found issues in <time>
  error: Panic: tough luck in refs::coinflip
      --> $TESTCASE_ROOT/refs.rs:9:8
    1 |  fn coinflip(b: &bool) -> i32 {
      |  --------------------------- 1: Entry point
      .  
    9 |          panic!("tough luck");
      |         ^^^^^^^^^^^^^^^^^^^^
      |         |
      |         Triggering operation
      |         2: Call trace
  
  error: Panic: tough luck again! in refs::coinflip_but_struct
      --> $TESTCASE_ROOT/refs.rs:29:8
   19 |  fn coinflip_but_struct(f1: &Foo, f2: &Foo) -> i32 {
      |  ------------------------------------------------ 1: Entry point
      .  
   29 |          panic!("tough luck again!");
      |         ^^^^^^^^^^^^^^^^^^^^^^^^^^^
      |         |
      |         Triggering operation
      |         2: Call trace
  
  [1]

  $ soteria-rust auto panic_helper.rs
  Compiling... done in <time>
  
  error: found issues in <time>
  bug: Misaligned pointer; expected 0x0000000000000008, received ((V|1| == 0x0000000000000000) ? 0x0000000000000008 : 0x0000000000000001) with offset 0x0000000000000000 in panic_helper::slice_index_order_fail
      --> $TESTCASE_ROOT/panic_helper.rs:10:4
    9 |  fn slice_index_order_fail() -> ! {
      |  ------------------------------- 1: Entry point
   10 |      unreachable!("slice index order fail")
      |     ^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^ Requires well-aligned pointer
  
  error: Panic in panic_helper::real_manifest
      --> $RUSTLIB/library/core/src/panicking.rs:242:4
  242 |      panic_fmt(format_args!("internal error: entered unreachable code: {}", *x));
      |     ^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^
      |     |
      |     Triggering operation
      |     3: Call trace
      --> $TESTCASE_ROOT/panic_helper.rs:21:8
   18 |  fn real_manifest() {
      |  ----------------- 1: Entry point
      .  
   21 |          unreachable!(false);
      |         ------------------- 2: Call trace
  
  [1]

  $ soteria-rust auto static_sentinel.rs
  Compiling... done in <time>
  
  note: No bugs found

  $ soteria-rust auto union_field.rs
  Compiling... done in <time>
  
  note: No bugs found

  $ soteria-rust auto construct_arc.rs
  Compiling... done in <time>
  
  note: No bugs found

Test bi-abduction with enums.
  $ soteria-rust auto enums.rs
  Compiling... done in <time>
  
  error: found issues in <time>
  error: Panic: explicit panic in enums::wait_this_is_bad
      --> $TESTCASE_ROOT/enums.rs:10:8
    8 |  fn wait_this_is_bad(x: Result<(), ()>) {
      |  ------------------------------------- 1: Entry point
    9 |      if soteria::nondet_bytes() {
   10 |          panic!()
      |         ^^^^^^^^
      |         |
      |         Triggering operation
      |         2: Call trace
  
  [1]
Test that leaks are propery detected.
  $ soteria-rust auto leak.rs
  Compiling... done in <time>
  
  error: found issues in <time>
  warning: Memory leak in leak::some_function
      --> $RUSTLIB/library/alloc/src/alloc.rs:157:8
  157 |            __rust_alloc(layout.size(), layout.alignment())
      |           ^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^
      |           |
      |           Triggering operation
      |           8: Allocation
      .    
  334 |                    let raw_ptr = if zeroed { alloc_zeroed(layout) } else { alloc(layout) };
      |                                                                           ------------- 7: Call trace
      .    
  455 |        const fn alloc_impl(&self, layout: Layout, zeroed: bool) -> Result<NonNull<[u8]>, AllocError> {
  456 | /          core::intrinsics::const_eval_select(
  457 | |              (layout, zeroed),
  458 | |              Global::alloc_impl_const,
  459 | |              Global::alloc_impl_runtime,
  460 | |          )
      | \---------' 6: Call trace
  461 |        }
      .    
  574 |            self.alloc_impl(layout, false)
      |           ------------------------------ 5: Call trace
      --> $RUSTLIB/library/alloc/src/boxed.rs:370:18
  326 |        match Global.allocate(layout) {
      |             ----------------------- 4: Call trace
      .    
  370 |            let ptr = box_new_uninit(<T as SizedTypeProperties>::LAYOUT) as *mut T;
      |                     -------------------------------------------------- 3: Call trace
      --> $TESTCASE_ROOT/leak.rs:2:21
    1 |    fn some_function() {
      |    ----------------- 1: Entry point
    2 |        std::mem::forget(Box::new(11));
      |                        ------------ 2: Call trace
  
  [1]

  $ soteria-rust auto global_no_leak.rs
  Compiling... done in <time>
  
  error: found issues in <time>
  bug: Misaligned pointer; expected 0x0000000000000008, received ((0x0000000000000000 == V|2|) ? 0x0000000000000008 : 0x0000000000000001) with offset 0x0000000000000000 in global_no_leak::test
      --> $TESTCASE_ROOT/global_no_leak.rs:5:13
    4 |  fn test() {
      |  -------- 1: Entry point
    5 |      let _ = *FOO;
      |              ^^^ Memory load
  
  [1]

An `extern "C"` `static mut`.
  $ soteria-rust auto extern-static-mut.rs 2>&1 | sed -E "s/'rustc' \([0-9]+\)/'rustc' (PID)/"
  Compiling... done in <time>
  
  note: No bugs found

This is a false positive
  $ soteria-rust auto keep_decay.rs
  Compiling... done in <time>
  
  note: No bugs found
  $ soteria-rust auto needs_fix.rs --stats stdout
  Compiling... done in <time>
  
  Statistics:
  • Z3 check-sat calls: 5
  • branch_on: branches 24.14% of calls (7 of 29)
  • Execution time: <time>
  • Steps: 3
  • Function calls: 2
  • Load accesses: 10 (90% through store)
  • SAT checks: 17 (0 unknowns)
  • SAT solving time: <time> (<%>)
  • Branches: 6 (2 unexplored)
  
  note: No bugs found

  $ soteria-rust auto struct_maybe_uninit.rs
  Compiling... done in <time>
  
  note: No bugs found
