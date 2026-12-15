Test memory leaks
  $ soteria-rust exec leak.rs
  Compiling... done in <time>
  => Running leak::main...
  error: leak::main: found issues in <time>, errors in 1 branch (out of 1)
  warning: Memory leak in leak::main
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
    1 |    fn main() {
      |    -------- 1: Leaking function
    2 |        std::mem::forget(Box::new(11));
      |                        ------------ 2: Call trace
  PC 1: ((V|1| ++ 0b00) <u 0x7ffffffffffffffb) /\
        (0x0000000000000004 <=u (V|1| ++ 0b00)) /\
        (0b00000000000000000000000000000000000000000000000000000000000001 <=u V|1|)
  
  [1]

Test reading the max and min chars (used to crash Charon-ML)
  $ soteria-rust exec char_min_max.rs
  Compiling... done in <time>
  => Running char_min_max::main...
  note: char_min_max::main: done in <time>, ran 1 branch
  PC 1: empty
  
Test casting between integer types
  $ soteria-rust exec int_casting.rs
  Compiling... done in <time>
  => Running int_casting::main...
  note: int_casting::main: done in <time>, ran 1 branch
  PC 1: empty
  
Test casting integers of any type to pointers
  $ soteria-rust exec int_ptr_casting.rs
  Compiling... done in <time>
  => Running int_ptr_casting::main...
  note: int_ptr_casting::main: done in <time>, ran 1 branch
  PC 1: empty
  
Test the checked arithmetic intrinsics
  $ soteria-rust exec checked_intrinsics.rs
  Compiling... done in <time>
  => Running checked_intrinsics::main...
  note: checked_intrinsics::main: done in <time>, ran 1 branch
  PC 1: empty
  
Splitting and merging, via a union
  $ soteria-rust exec split_merges.rs
  Compiling... done in <time>
  => Running split_merges::endianness...
  note: split_merges::endianness: done in <time>, ran 1 branch
  PC 1: empty
  
  => Running split_merges::uninit_gap...
  error: split_merges::uninit_gap: found issues in <time>, errors in 1 branch (out of 1)
  bug: Uninitialized memory access in split_merges::uninit_gap
      --> $TESTCASE_ROOT/split_merges.rs:64:8
   52 |  fn uninit_gap() {
      |  -------------- 1: Entry point
      .  
   64 |          assert_eq!(x.as_u32, 0x1234_5678);
      |         ^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^ Memory load
  PC 1: empty
  
  [1]
Test unwinding, and catching that unwind; we need to ignore leaks as this uses a Box.
  $ soteria-rust exec unwind.rs --ignore-leaks
  Compiling... done in <time>
  => Running unwind::main...
  note: unwind::main: done in <time>, ran 2 branches
  PC 1: (0x01 == V|1|) /\ (0x0000000000000001 <=u V|2|) /\
        (V|2| <=u 0x7ffffffffffffffd) /\ (0x01 == V|1|)
  PC 2: (0x00 == V|1|) /\ (0x00 == V|1|)
  
Test that we properly handle the niche optimisation
  $ soteria-rust exec niche_optim.rs --ignore-leaks
  Compiling... done in <time>
  => Running niche_optim::main...
  note: niche_optim::main: done in <time>, ran 1 branch
  PC 1: empty
  
Test function calls on function pointers
  $ soteria-rust exec fn_ptr.rs
  Compiling... done in <time>
  => Running fn_ptr::fn_ptr_call...
  note: fn_ptr::fn_ptr_call: done in <time>, ran 1 branch
  PC 1: empty
  
  => Running fn_ptr::fn_ptr_read...
  error: fn_ptr::fn_ptr_read: found issues in <time>, errors in 1 branch (out of 1)
  bug: Accessed function pointer's pointee in fn_ptr::fn_ptr_read
      --> $TESTCASE_ROOT/fn_ptr.rs:25:17
   21 |  fn fn_ptr_read() {
      |  --------------- 1: Entry point
      .  
   25 |          let _b = *ptr;
      |                  ^^^^ Memory load
  PC 1: empty
  
  => Running fn_ptr::fn_ptr_write...
  error: fn_ptr::fn_ptr_write: found issues in <time>, errors in 1 branch (out of 1)
  bug: Accessed function pointer's pointee in fn_ptr::fn_ptr_write
      --> $TESTCASE_ROOT/fn_ptr.rs:34:8
   30 |  fn fn_ptr_write() {
      |  ---------------- 1: Entry point
      .  
   34 |          *ptr = 0;
      |         ^^^^^^^^ Memory store
  PC 1: empty
  
  [1]

Check strict provenance disables int to ptr casts
  $ soteria-rust exec provenance.rs --provenance strict
  Compiling... done in <time>
  => Running provenance::with_exposed...
  error: provenance::with_exposed: found issues in <time>, errors in 1 branch (out of 1)
  bug: Attempted to cast an integer to an pointer with strict provenance in provenance::with_exposed
       --> $RUSTLIB/library/core/src/ptr/mod.rs:1033:4
  1033 |      addr as *const T
       |     ^^^^^^^^^^^^^^^^ Casting integer to pointer
       --> $TESTCASE_ROOT/provenance.rs:6:17
     2 |  fn with_exposed() {
       |  ---------------- 1: Entry point
       .  
     6 |      let p_back = std::ptr::with_exposed_provenance::<u8>(p_int) as *mut u8;
       |                  ---------------------------------------------- 2: Call trace
  PC 1: (0x0000000000000001 <=u V|1|) /\ (V|1| <=u 0x7ffffffffffffffd)
  
  [1]

Check permissive provenance allows int to ptr casts
  $ soteria-rust exec provenance.rs --provenance permissive
  Compiling... done in <time>
  => Running provenance::with_exposed...
  note: provenance::with_exposed: done in <time>, ran 1 branch
  PC 1: (0x0000000000000001 <=u V|1|) /\ (V|1| <=u 0x7ffffffffffffffd)
  
Distinct allocations get distinct base addresses, so they can never alias
  $ soteria-rust exec distinct_allocs.rs --stats stats.json && check_stat stats.json soteria-rust.decayed_pointers 0
  Compiling... done in <time>
  => Running distinct_allocs::distinct_allocs_dont_alias...
  note: distinct_allocs::distinct_allocs_dont_alias: done in <time>, ran 1 branch
  PC 1: empty
  
Distinct allocations do not overlap, so an address within one is never the
start of another
  $ soteria-rust exec disjoint_allocs.rs
  Compiling... done in <time>
  => Running disjoint_allocs::disjoint_allocs...
  note: disjoint_allocs::disjoint_allocs: done in <time>, ran 2 branches
  PC 1: (((0x0000000000000010 +ck V|2|) <=u V|3|) || ((0x0000000000000001 +ck V|3|) <=u V|2|)) /\
        distinct(V|2-3|) /\ (V|3| != (V|1| + V|2|)) /\
        (V|1| <=u 0x000000000000000f) /\ (0x0000000000000001 <=u V|2|) /\
        (V|2| <=u 0x7fffffffffffffee) /\ (0x0000000000000001 <=u V|3|) /\
        (V|3| <=u 0x7ffffffffffffffd)
  PC 2: (((0x0000000000000010 +ck V|2|) <=u V|3|) || ((0x0000000000000001 +ck V|3|) <=u V|2|)) /\
        distinct(V|2-3|) /\ (0x0000000000000010 <=u V|1|) /\
        (0x0000000000000001 <=u V|2|) /\ (V|2| <=u 0x7fffffffffffffee) /\
        (0x0000000000000001 <=u V|3|) /\ (V|3| <=u 0x7ffffffffffffffd)
  
Check corner cases with permissive provenance, around transmutes
  $ soteria-rust exec provenance_transmute.rs --provenance permissive
  Compiling... done in <time>
  => Running provenance_transmute::addr_doesnt_expose...
  error: provenance_transmute::addr_doesnt_expose: found issues in <time>, errors in 1 branch (out of 1)
  bug: Dangling pointer in provenance_transmute::addr_doesnt_expose
      --> $TESTCASE_ROOT/provenance_transmute.rs:9:8
    2 |  fn addr_doesnt_expose() {
      |  ---------------------- 1: Entry point
      .  
    9 |          *p_back = 1;
      |         ^^^^^^^^^^^ Memory store
  PC 1: (0x0000000000000001 <=u V|1|) /\ (V|1| <=u 0x7ffffffffffffffd)
  
  => Running provenance_transmute::transmute_doesnt_restore_provenance...
  error: provenance_transmute::transmute_doesnt_restore_provenance: found issues in <time>, errors in 1 branch (out of 1)
  bug: Dangling pointer in provenance_transmute::transmute_doesnt_restore_provenance
      --> $TESTCASE_ROOT/provenance_transmute.rs:22:8
   15 |  fn transmute_doesnt_restore_provenance() {
      |  --------------------------------------- 1: Entry point
      .  
   22 |          *p_back = 1;
      |         ^^^^^^^^^^^ Memory store
  PC 1: (0x0000000000000001 <=u V|1|) /\ (V|1| <=u 0x7ffffffffffffffd)
  
  [1]

Test transmutations keeping the bit-patterns the same
  $ soteria-rust exec transmute_roundtrip.rs
  Compiling... done in <time>
  => Running transmute_roundtrip::one_way_u32_f32...
  note: transmute_roundtrip::one_way_u32_f32: done in <time>, ran 1 branch
  PC 1: !(fis(NaN)(bv2f[F32](V|1|))) /\ (V|1| == V|2|) /\
        (bv2f[F32](V|1|) == bv2f[F32](V|2|))
  
  => Running transmute_roundtrip::one_way_f32_u32...
  note: transmute_roundtrip::one_way_f32_u32: done in <time>, ran 2 branches
  PC 1: fis(NaN)(V|1|) /\ fis(NaN)(V|1|) /\ (bv2f[F32](V|2|) == V|1|)
  PC 2: !(fis(NaN)(V|1|)) /\ !(fis(NaN)(V|1|)) /\ (bv2f[F32](V|2|) == V|1|)
  
  => Running transmute_roundtrip::two_way_u32_i32...
  note: transmute_roundtrip::two_way_u32_i32: done in <time>, ran 1 branch
  PC 1: empty
  
  => Running transmute_roundtrip::two_way_u8x4_u16x2...
  note: transmute_roundtrip::two_way_u8x4_u16x2: done in <time>, ran 1 branch
  PC 1: empty
  
Test built-in checks panic, while unchecked operations are UB
  $ soteria-rust exec builtin_checks.rs
  Compiling... done in <time>
  => Running builtin_checks::index_out_of_bounds...
  error: builtin_checks::index_out_of_bounds: found issues in <time>, errors in 1 branch (out of 3)
  error: Panic: index out of bounds: the len is 0x0000000000000003 but the index is V|1| in builtin_checks::index_out_of_bounds
      --> $TESTCASE_ROOT/builtin_checks.rs:5:12
    2 |  fn index_out_of_bounds() {
      |  ----------------------- 1: Entry point
      .  
    5 |      let _ = v[i];
      |             ^^^^ Triggering operation
  PC 1: (0x0000000000000003 <=u V|1|)
  
  => Running builtin_checks::get_unchecked_out_of_bounds...
  error: builtin_checks::get_unchecked_out_of_bounds: found issues in <time>, errors in 1 branch (out of 4)
  bug: Out of bounds in builtin_checks::get_unchecked_out_of_bounds
      --> $RUSTLIB/library/core/src/slice/index.rs:232:17
  232 |          unsafe { slice_get_unchecked(slice, self) }
      |                  ^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^ Triggering operation
      --> $RUSTLIB/library/core/src/slice/mod.rs:715:23
  715 |          unsafe { &mut *index.get_unchecked_mut(self) }
      |                        ----------------------------- 3: Call trace
      --> $TESTCASE_ROOT/builtin_checks.rs:13:14
    9 |  fn get_unchecked_out_of_bounds() {
      |  ------------------------------- 1: Entry point
      .  
   13 |      unsafe { *s.get_unchecked_mut(i) = 0 };
      |               ---------------------- 2: Call trace
  PC 1: (0x0000000000000003 <=u V|1|)
  
  => Running builtin_checks::add_overflow...
  error: builtin_checks::add_overflow: found issues in <time>, errors in 1 branch (out of 2)
  error: Panic: attempt to compute `V|1| + 0x01`, which would overflow in builtin_checks::add_overflow
      --> $TESTCASE_ROOT/builtin_checks.rs:19:12
   17 |  fn add_overflow() {
      |  ---------------- 1: Entry point
   18 |      let a: u8 = soteria::nondet_bytes();
   19 |      let _ = a + 1;
      |             ^^^^^ Triggering operation
  PC 1: (V|1| == 0xff) /\ (V|1| == 0xff)
  
  => Running builtin_checks::div_by_zero...
  error: builtin_checks::div_by_zero: found issues in <time>, errors in 1 branch (out of 2)
  error: Panic: attempt to divide `V|1|` by zero in builtin_checks::div_by_zero
      --> $TESTCASE_ROOT/builtin_checks.rs:26:12
   23 |  fn div_by_zero() {
      |  --------------- 1: Entry point
      .  
   26 |      let _ = a / b;
      |             ^^^^^ Triggering operation
  PC 1: (0x00 == V|2|) /\ (0x00 == V|2|)
  
  => Running builtin_checks::neg_overflow...
  error: builtin_checks::neg_overflow: found issues in <time>, errors in 1 branch (out of 2)
  error: Panic: attempt to negate `V|1|`, which would overflow in builtin_checks::neg_overflow
      --> $TESTCASE_ROOT/builtin_checks.rs:32:12
   30 |  fn neg_overflow() {
      |  ---------------- 1: Entry point
   31 |      let a: i8 = soteria::nondet_bytes();
   32 |      let _ = -a;
      |             ^^ Triggering operation
  PC 1: (V|1| == 0x80) /\ (V|1| == 0x80)
  
  => Running builtin_checks::failed_check_unwinds...
  error: builtin_checks::failed_check_unwinds: found issues in <time>, errors in 2 branches (out of 2)
  error: Panic: dropped in builtin_checks::failed_check_unwinds
      --> $RUSTLIB/library/core/src/ptr/mod.rs:853:1
  852 |      #[lang = "drop_glue"]
  853 |      pub(crate) const unsafe fn drop_glue<T: PointeeSized>(_: &mut T)
      | /----'
      | | /--'
  854 | | |  where
  855 | | |      T: [const] Destruct,
      | \-|  ----------------------' 3: Call trace
      |   \------------------------' 4: Call trace
  856 |      {
      --> $TESTCASE_ROOT/builtin_checks.rs:38:8
   38 |              soteria::panic("dropped");
      |             ^^^^^^^^^^^^^^^^^^^^^^^^^
      |             |
      |             Triggering operation
      |             5: Call trace
      .      
   45 |      fn failed_check_unwinds() {
      |      ------------------------ 1: Entry point
      .      
   48 |          let _ = a + 1;
      |                         - 2: Call trace
  PC 1: (V|1| <=u 0xfe)
  
  bug: Terminated unwind in builtin_checks::failed_check_unwinds
      --> $TESTCASE_ROOT/builtin_checks.rs:49:1
   45 |  fn failed_check_unwinds() {
      |  ------------------------ 1: Entry point
      .  
   48 |      let _ = a + 1;
      |                     ^ Triggering operation
  PC 1: (V|1| == 0xff) /\ (V|1| == 0xff)
  
  [1]
Test null and dangling pointers
  $ soteria-rust exec dangling_ptrs.rs
  Compiling... done in <time>
  => Running dangling_ptrs::access_zst...
  note: dangling_ptrs::access_zst: done in <time>, ran 1 branch
  PC 1: ((V|1| ++ 0b00) <u 0x7ffffffffffffffb) /\
        (0x0000000000000004 <=u (V|1| ++ 0b00)) /\
        (0b00000000000000000000000000000000000000000000000000000000000001 <=u V|1|)
  
  => Running dangling_ptrs::get_discriminant_zst...
  note: dangling_ptrs::get_discriminant_zst: done in <time>, ran 1 branch
  PC 1: ((V|1| ++ 0b00) <u 0x7ffffffffffffffb) /\
        (0x0000000000000004 <=u (V|1| ++ 0b00)) /\
        (((0x0000000000000004 +ck (V|1| ++ 0b00)) <=u (V|2| ++ 0b00)) || ((0x0000000000000004 +ck (V|2| ++ 0b00)) <=u (V|1| ++ 0b00))) /\
        distinct((V|1| ++ 0b00), (V|2| ++ 0b00)) /\
        ((V|2| ++ 0b00) <u 0x7ffffffffffffffb) /\
        (0x0000000000000004 <=u (V|2| ++ 0b00)) /\
        (0b00000000000000000000000000000000000000000000000000000000000001 <=u V|1|) /\
        (0b00000000000000000000000000000000000000000000000000000000000001 <=u V|2|)
  
  => Running dangling_ptrs::null_ptr_not_zst...
  error: dangling_ptrs::null_ptr_not_zst: found issues in <time>, errors in 1 branch (out of 1)
  bug: Null dereference in dangling_ptrs::null_ptr_not_zst
      --> $TESTCASE_ROOT/dangling_ptrs.rs:63:29
   61 |  fn null_ptr_not_zst() {
      |  -------------------- 1: Entry point
   62 |      let ptr: *const u32 = std::ptr::null();
   63 |      let _val: u32 = unsafe { *ptr };
      |                              ^^^^ Memory load
  PC 1: empty
  
  => Running dangling_ptrs::dangling_ptr_not_zst...
  error: dangling_ptrs::dangling_ptr_not_zst: found issues in <time>, errors in 1 branch (out of 1)
  bug: Dangling pointer in dangling_ptrs::dangling_ptr_not_zst
      --> $TESTCASE_ROOT/dangling_ptrs.rs:69:28
   67 |  fn dangling_ptr_not_zst() {
      |  ------------------------ 1: Entry point
   68 |      let ptr: *const u8 = 0xdeadbeef as *const u8;
   69 |      let _val: u8 = unsafe { *ptr };
      |                             ^^^^ Memory load
  PC 1: empty
  
  [1]

Test exposing function pointers
  $ soteria-rust exec expose_fn_ptr.rs
  Compiling... done in <time>
  => Running expose_fn_ptr::main...
  note: expose_fn_ptr::main: done in <time>, ran 1 branch
  PC 1: ((V|1| ++ 0x0) <u 0x7ffffffffffffffe) /\
        (0x0000000000000010 <=u (V|1| ++ 0x0))
  
Test thread local statics; the two warnings due to opaque functions are to be expected, as we do not run the test suite with a sysroot.
  $ soteria-rust exec thread_local.rs --target aarch64-apple-darwin
  Compiling... done in <time>
  => Running thread_local::pub_static_cell...
  note: thread_local::pub_static_cell: done in <time>, ran 1 branch
  PC 1: ((V|1| ++ 0b00) <u 0x7ffffffffffffffb) /\
        (0x0000000000000004 <=u (V|1| ++ 0b00)) /\
        (0b00000000000000000000000000000000000000000000000000000000000001 <=u V|1|)
  
  => Running thread_local::static_ref_cell...
  note: thread_local::static_ref_cell: done in <time>, ran 1 branch
  PC 1: ((V|1| ++ 0b00) <u 0x7ffffffffffffff7) /\
        (0x0000000000000004 <=u (V|1| ++ 0b00)) /\
        (((0x0000000000000008 +ck (V|1| ++ 0b00)) <=u (V|2| ++ 0x0)) || ((0x0000000000000040 +ck (V|2| ++ 0x0)) <=u (V|1| ++ 0b00))) /\
        distinct((V|1| ++ 0b00), (V|2| ++ 0x0)) /\
        ((V|2| ++ 0x0) <u 0x7fffffffffffffbf) /\
        (0x0000000000000010 <=u (V|2| ++ 0x0)) /\
        (((0x0000000000000008 +ck (V|1| ++ 0b00)) <=u (V|3| ++ 0b000)) || ((0x0000000000000028 +ck (V|3| ++ 0b000)) <=u (V|1| ++ 0b00))) /\
        (((0x0000000000000040 +ck (V|2| ++ 0x0)) <=u (V|3| ++ 0b000)) || ((0x0000000000000028 +ck (V|3| ++ 0b000)) <=u (V|2| ++ 0x0))) /\
        distinct((V|1| ++ 0b00), (V|2| ++ 0x0), (V|3| ++ 0b000)) /\
        ((V|3| ++ 0b000) <u 0x7fffffffffffffd7) /\
        (0x0000000000000008 <=u (V|3| ++ 0b000)) /\
        (0b00000000000000000000000000000000000000000000000000000000000001 <=u V|1|) /\
        (0x000000000000001 <=u V|2|) /\
        (0b0000000000000000000000000000000000000000000000000000000000001 <=u V|3|)
  
  => Running thread_local::pub_static_from_const_expr...
  note: thread_local::pub_static_from_const_expr: done in <time>, ran 1 branch
  PC 1: ((V|1| ++ 0x0) <u 0x7fffffffffffffbf) /\
        (0x0000000000000010 <=u (V|1| ++ 0x0)) /\
        (((0x0000000000000040 +ck (V|1| ++ 0x0)) <=u (V|2| ++ 0b000)) || ((0x0000000000000028 +ck (V|2| ++ 0b000)) <=u (V|1| ++ 0x0))) /\
        distinct((V|1| ++ 0x0), (V|2| ++ 0b000)) /\
        ((V|2| ++ 0b000) <u 0x7fffffffffffffd7) /\
        (0x0000000000000008 <=u (V|2| ++ 0b000)) /\
        (0x000000000000001 <=u V|1|) /\
        (0b0000000000000000000000000000000000000000000000000000000000001 <=u V|2|)
  

This test must be run separtely on linux and macos as it yields different error messages.
  $ soteria-rust exec thread_local.rs --target x86_64-unknown-linux-gnu
  Compiling... done in <time>
  => Running thread_local::pub_static_cell...
  note: thread_local::pub_static_cell: done in <time>, ran 1 branch
  PC 1: ((V|1| ++ 0b00) <u 0x7ffffffffffffffb) /\
        (0x0000000000000004 <=u (V|1| ++ 0b00)) /\
        (0b00000000000000000000000000000000000000000000000000000000000001 <=u V|1|)
  
  => Running thread_local::static_ref_cell...
  warning: An atomic intrinsic was encountered; it will be executed as sequential code
  note: thread_local::static_ref_cell: done in <time>, ran 1 branch
  PC 1: ((V|1| ++ 0b00) <u 0x7ffffffffffffff7) /\
        (0x0000000000000004 <=u (V|1| ++ 0b00)) /\
        (((0x0000000000000008 +ck (V|1| ++ 0b00)) <=u (V|2| ++ 0x0)) || ((0x0000000000000040 +ck (V|2| ++ 0x0)) <=u (V|1| ++ 0b00))) /\
        distinct((V|1| ++ 0b00), (V|2| ++ 0x0)) /\
        ((V|2| ++ 0x0) <u 0x7fffffffffffffbf) /\
        (0x0000000000000010 <=u (V|2| ++ 0x0)) /\
        (((0x0000000000000008 +ck (V|1| ++ 0b00)) <=u (V|3| ++ 0b000)) || ((0x0000000000000028 +ck (V|3| ++ 0b000)) <=u (V|1| ++ 0b00))) /\
        (((0x0000000000000040 +ck (V|2| ++ 0x0)) <=u (V|3| ++ 0b000)) || ((0x0000000000000028 +ck (V|3| ++ 0b000)) <=u (V|2| ++ 0x0))) /\
        distinct((V|1| ++ 0b00), (V|2| ++ 0x0), (V|3| ++ 0b000)) /\
        ((V|3| ++ 0b000) <u 0x7fffffffffffffd7) /\
        (0x0000000000000008 <=u (V|3| ++ 0b000)) /\
        (0b00000000000000000000000000000000000000000000000000000000000001 <=u V|1|) /\
        (0x000000000000001 <=u V|2|) /\
        (0b0000000000000000000000000000000000000000000000000000000000001 <=u V|3|)
  
  => Running thread_local::pub_static_from_const_expr...
  note: thread_local::pub_static_from_const_expr: done in <time>, ran 1 branch
  PC 1: ((V|1| ++ 0x0) <u 0x7fffffffffffffbf) /\
        (0x0000000000000010 <=u (V|1| ++ 0x0)) /\
        (((0x0000000000000040 +ck (V|1| ++ 0x0)) <=u (V|2| ++ 0b000)) || ((0x0000000000000028 +ck (V|2| ++ 0b000)) <=u (V|1| ++ 0x0))) /\
        distinct((V|1| ++ 0x0), (V|2| ++ 0b000)) /\
        ((V|2| ++ 0b000) <u 0x7fffffffffffffd7) /\
        (0x0000000000000008 <=u (V|2| ++ 0b000)) /\
        (0x000000000000001 <=u V|1|) /\
        (0b0000000000000000000000000000000000000000000000000000000000001 <=u V|2|)
  

Test cloning ZSTs works; in particular, this generates a function with an empty body that just returns, so if we don't handle the ZST case we get an uninit access.
  $ soteria-rust exec clone_zst.rs
  Compiling... done in <time>
  => Running clone_zst::main...
  note: clone_zst::main: done in <time>, ran 1 branch
  PC 1: empty
  
--fail-fast should stop symbolic execution upon the first error encountered
  $ soteria-rust exec fail_fast.rs --fail-fast
  Compiling... done in <time>
  => Running fail_fast::main...
  error: fail_fast::main: found an issue in <time> after exploring 1 branch -- stopped immediately (fail-fast)
  error: Panic: ok in fail_fast::main
      --> $TESTCASE_ROOT/fail_fast.rs:4:8
    1 |  fn main() {
      |  -------- 1: Entry point
      .  
    4 |          panic!("ok");
      |         ^^^^^^^^^^^^
      |         |
      |         Triggering operation
      |         2: Call trace
  PC 1: (0x01 == V|1|) /\ (0x01 == V|1|)
  
  [1]

Test recursive validity check for references; disabled
  $ soteria-rust exec ref_validity.rs --reference-to-invalid-memory=allow
  Compiling... done in <time>
  => Running ref_validity::test_uninit_ref...
  note: ref_validity::test_uninit_ref: done in <time>, ran 1 branch
  PC 1: ((V|1| ++ 0b00) <u 0x7ffffffffffffffb) /\
        (0x0000000000000004 <=u (V|1| ++ 0b00)) /\
        (0b00000000000000000000000000000000000000000000000000000000000001 <=u V|1|)
  
  => Running ref_validity::test_dangling_ref...
  error: ref_validity::test_dangling_ref: found issues in <time>, errors in 1 branch (out of 1)
  bug: Dangling pointer in ref_validity::test_dangling_ref
      --> $TESTCASE_ROOT/ref_validity.rs:17:37
   14 |  fn test_dangling_ref() {
      |  --------------------- 1: Entry point
      .  
   17 |      let as_ref: &[u32; 2] = unsafe { &*as_ptr };
      |                                      ^^^^^^^^ Dangling check
  PC 1: ((V|1| ++ 0b00) <u 0x7ffffffffffffffb) /\
        (0x0000000000000004 <=u (V|1| ++ 0b00)) /\
        (0b00000000000000000000000000000000000000000000000000000000000001 <=u V|1|)
  
  => Running ref_validity::test_unaligned_ref...
  error: ref_validity::test_unaligned_ref: found issues in <time>, errors in 1 branch (out of 1)
  bug: Misaligned pointer; expected 0x0000000000000008, received 0x0000000000000004 with offset 0x0000000000000000 in ref_validity::test_unaligned_ref
      --> $TESTCASE_ROOT/ref_validity.rs:25:32
   22 |  fn test_unaligned_ref() {
      |  ---------------------- 1: Entry point
      .  
   25 |      let as_ref: &u64 = unsafe { &*as_ptr };
      |                                 ^^^^^^^^ Requires well-aligned pointer
  PC 1: ((V|1| ++ 0b00) <u 0x7ffffffffffffff7) /\
        (0x0000000000000004 <=u (V|1| ++ 0b00)) /\
        (0b00000000000000000000000000000000000000000000000000000000000001 <=u V|1|)
  
  [1]

Test recursive validity check for references; enabled
  $ soteria-rust exec ref_validity.rs --reference-to-invalid-memory=deny
  Compiling... done in <time>
  => Running ref_validity::test_uninit_ref...
  error: ref_validity::test_uninit_ref: found issues in <time>, errors in 1 branch (out of 1)
  bug: Invalid reference: Uninitialized memory access in ref_validity::test_uninit_ref
      --> $TESTCASE_ROOT/ref_validity.rs:7:32
    4 |  fn test_uninit_ref() {
      |  ------------------- 1: Entry point
      .  
    7 |      let as_ref: &u32 = unsafe { &*as_ptr };
      |                                 ^^^^^^^^ Fake read
  PC 1: ((V|1| ++ 0b00) <u 0x7ffffffffffffffb) /\
        (0x0000000000000004 <=u (V|1| ++ 0b00)) /\
        (0b00000000000000000000000000000000000000000000000000000000000001 <=u V|1|)
  
  => Running ref_validity::test_dangling_ref...
  error: ref_validity::test_dangling_ref: found issues in <time>, errors in 1 branch (out of 1)
  bug: Dangling pointer in ref_validity::test_dangling_ref
      --> $TESTCASE_ROOT/ref_validity.rs:17:37
   14 |  fn test_dangling_ref() {
      |  --------------------- 1: Entry point
      .  
   17 |      let as_ref: &[u32; 2] = unsafe { &*as_ptr };
      |                                      ^^^^^^^^ Dangling check
  PC 1: ((V|1| ++ 0b00) <u 0x7ffffffffffffffb) /\
        (0x0000000000000004 <=u (V|1| ++ 0b00)) /\
        (0b00000000000000000000000000000000000000000000000000000000000001 <=u V|1|)
  
  => Running ref_validity::test_unaligned_ref...
  error: ref_validity::test_unaligned_ref: found issues in <time>, errors in 1 branch (out of 1)
  bug: Misaligned pointer; expected 0x0000000000000008, received 0x0000000000000004 with offset 0x0000000000000000 in ref_validity::test_unaligned_ref
      --> $TESTCASE_ROOT/ref_validity.rs:25:32
   22 |  fn test_unaligned_ref() {
      |  ---------------------- 1: Entry point
      .  
   25 |      let as_ref: &u64 = unsafe { &*as_ptr };
      |                                 ^^^^^^^^ Requires well-aligned pointer
  PC 1: ((V|1| ++ 0b00) <u 0x7ffffffffffffff7) /\
        (0x0000000000000004 <=u (V|1| ++ 0b00)) /\
        (0b00000000000000000000000000000000000000000000000000000000000001 <=u V|1|)
  
  [1]

Test recursive validity check for references; warn
  $ soteria-rust exec ref_validity.rs --reference-to-invalid-memory=warn
  Compiling... done in <time>
  => Running ref_validity::test_uninit_ref...
  warning: Invalid reference: Uninitialized memory access
      --> $TESTCASE_ROOT/ref_validity.rs:7:32
    4 |  fn test_uninit_ref() {
      |  ------------------- 1: Entry point
      .  
    7 |      let as_ref: &u32 = unsafe { &*as_ptr };
      |                                 ^^^^^^^^ Triggering operation
  note: ref_validity::test_uninit_ref: done in <time>, ran 1 branch
  PC 1: ((V|1| ++ 0b00) <u 0x7ffffffffffffffb) /\
        (0x0000000000000004 <=u (V|1| ++ 0b00)) /\
        (0b00000000000000000000000000000000000000000000000000000000000001 <=u V|1|)
  
  => Running ref_validity::test_dangling_ref...
  error: ref_validity::test_dangling_ref: found issues in <time>, errors in 1 branch (out of 1)
  bug: Dangling pointer in ref_validity::test_dangling_ref
      --> $TESTCASE_ROOT/ref_validity.rs:17:37
   14 |  fn test_dangling_ref() {
      |  --------------------- 1: Entry point
      .  
   17 |      let as_ref: &[u32; 2] = unsafe { &*as_ptr };
      |                                      ^^^^^^^^ Dangling check
  PC 1: ((V|1| ++ 0b00) <u 0x7ffffffffffffffb) /\
        (0x0000000000000004 <=u (V|1| ++ 0b00)) /\
        (0b00000000000000000000000000000000000000000000000000000000000001 <=u V|1|)
  
  => Running ref_validity::test_unaligned_ref...
  error: ref_validity::test_unaligned_ref: found issues in <time>, errors in 1 branch (out of 1)
  bug: Misaligned pointer; expected 0x0000000000000008, received 0x0000000000000004 with offset 0x0000000000000000 in ref_validity::test_unaligned_ref
      --> $TESTCASE_ROOT/ref_validity.rs:25:32
   22 |  fn test_unaligned_ref() {
      |  ---------------------- 1: Entry point
      .  
   25 |      let as_ref: &u64 = unsafe { &*as_ptr };
      |                                 ^^^^^^^^ Requires well-aligned pointer
  PC 1: ((V|1| ++ 0b00) <u 0x7ffffffffffffff7) /\
        (0x0000000000000004 <=u (V|1| ++ 0b00)) /\
        (0b00000000000000000000000000000000000000000000000000000000000001 <=u V|1|)
  
  [1]

Test exactly-evaluated float operations, at every precision
  $ soteria-rust exec float_ops.rs --stats stdout
  Compiling... done in <time>
  => Running float_ops::arithmetic...
  note: float_ops::arithmetic: done in <time>, ran 1 branch
  PC 1: empty
  
  => Running float_ops::precision...
  note: float_ops::precision: done in <time>, ran 1 branch
  PC 1: empty
  
  => Running float_ops::classification...
  note: float_ops::classification: done in <time>, ran 1 branch
  PC 1: empty
  
  => Running float_ops::min_max...
  note: float_ops::min_max: done in <time>, ran 1 branch
  PC 1: empty
  
  => Running float_ops::signed_zeros...
  note: float_ops::signed_zeros: done in <time>, ran 1 branch
  PC 1: empty
  
  => Running float_ops::comparisons...
  note: float_ops::comparisons: done in <time>, ran 1 branch
  PC 1: empty
  
  => Running float_ops::rounding...
  note: float_ops::rounding: done in <time>, ran 1 branch
  PC 1: empty
  
  => Running float_ops::square_root...
  note: float_ops::square_root: done in <time>, ran 1 branch
  PC 1: empty
  
  => Running float_ops::bit_patterns...
  note: float_ops::bit_patterns: done in <time>, ran 1 branch
  PC 1: empty
  
  => Running float_ops::int_conversions...
  note: float_ops::int_conversions: done in <time>, ran 1 branch
  PC 1: empty
  
  => Running float_ops::saturating_int_casts...
  note: float_ops::saturating_int_casts: done in <time>, ran 1 branch
  PC 1: empty
  
  => Running float_ops::float_casts...
  note: float_ops::float_casts: done in <time>, ran 1 branch
  PC 1: empty
  
  => Running float_ops::symbolic...
  note: float_ops::symbolic: done in <time>, ran 1 branch
  PC 1: (1f <. V|1|) /\ (V|1| <. 2f) /\ (2f <. (V|1| +. V|1|)) /\
        ((V|1| +. V|1|) <. 4f) /\ (0f <. V|2|) /\ fis(NaN)(V|3|) /\
        !((V|3| <. 0f)) /\ (V|4| <. 0f) /\ fis(NaN)(sqrt.(V|4|)) /\
        (0f <. V|5|) /\ (V|5| <. 3f) /\
        (V|5| ==. ((fisneg(V|5|) == fisneg((V|5| rem. 3f))) ? (V|5| rem. 3f) : ((V|5| rem. 3f) +. (fisneg(V|5|) ? -3f : 3f)))) /\
        (1f <. V|6|) /\ !(fis(Subnormal)(V|6|)) /\ !(fis(NaN)(V|6|)) /\
        (2f == V|2|) /\ (4f == (V|2| *. V|2|))
  
  => Running float_ops::symbolic_casts...
  note: float_ops::symbolic_casts: done in <time>, ran 1 branch
  PC 1: fis(NaN)(V|1|) /\ fis(Infinite)(V|2|) /\ (0f <. V|2|) /\
        ((2.14748365E+9f <=. V|2|) || (0x7fffffff == f2sbv[Truncate,32](V|2|))) /\
        !((V|2| <=. -2.14748365E+9f)) /\ !(fis(NaN)(V|2|)) /\
        ((256f <=. V|2|) || (0xff == f2ubv[Truncate,8](V|2|))) /\
        !((V|2| <=. 0f)) /\ (V|3| <. -1.0E+30f) /\ !(fis(NaN)(V|3|)) /\
        ((V|3| <=. -32768f) || ((0x8000 == f2sbv[Truncate,16](V|3|)) && !((32768f <=. V|3|)))) /\
        ((V|3| <=. 0f) || ((0x00000000 == f2ubv[Truncate,32](V|3|)) && !((4294967296f <=. V|3|)))) /\
        !(fis(Infinite)(V|4|)) /\ !(fis(NaN)(V|4|)) /\
        (V|4| ==. f2f[NearestTiesToEven,F32](f2f[NearestTiesToEven,F64](V|4|))) /\
        (fis(NaN)(V|5|) || fisneg(V|5|)) /\ fis(Zero)(V|5|) /\
        (0x8000000000000000 == V|6|) /\ (0x8000000000000000 == V|6|) /\
        (V|5| == bv2f[F64](V|6|))
  
  Statistics:
  • Z3 check-sat calls: 27
  • branch_on: branches 0.72% of calls (16 of 2207)
  • Execution time: <time>
  • Steps: 567
  • Function calls: 257
  • Load accesses: 807 (100% through store)
  • Allocations: 50
  • SAT checks: 49 (0 unknowns)
  • SAT solving time: <time> (<%>)
  • Branches: 30 (0 unexplored)
  

Test approximation of complex float operations -- warn (default)
  $ soteria-rust exec approx_float.rs
  Compiling... done in <time>
  => Running approx_float::main...
  warning: A complex floating point intrinsic was encountered; it will be executed with a significant over-approximation.
  note: approx_float::main: done in <time>, ran 1 branch
  PC 1: !(fis(Infinite)(V|1|)) /\ !(fis(NaN)(V|1|)) /\
        ((V|2| == 1f) || !(fis(Zero)(V|1|))) /\ (-1f <=. V|2|) /\ (V|2| <=. 1f)
  

Test approximation of complex float operations -- denied
  $ soteria-rust exec approx_float.rs --approx-floating-ops deny
  Compiling... done in <time>
  => Running approx_float::main...
  note: approx_float::main: done in <time>, ran 0 branches
  
  

Test approximation of complex float operations -- allowed
  $ soteria-rust exec approx_float.rs --approx-floating-ops allow
  Compiling... done in <time>
  => Running approx_float::main...
  note: approx_float::main: done in <time>, ran 1 branch
  PC 1: !(fis(Infinite)(V|1|)) /\ !(fis(NaN)(V|1|)) /\
        ((V|2| == 1f) || !(fis(Zero)(V|1|))) /\ (-1f <=. V|2|) /\ (V|2| <=. 1f)
  
Test enum constructors as functions; this broke with a rust toolchain update
  $ soteria-rust exec enum_constructor.rs
  Compiling... done in <time>
  => Running enum_constructor::main...
  note: enum_constructor::main: done in <time>, ran 1 branch
  PC 1: empty
  
Print the callgraph
  $ soteria-rust exec callgraph.rs --dump-callgraph callgraph.dot && cat callgraph.dot
  Compiling... done in <time>
  => Running callgraph::main...
  note: callgraph::main: done in <time>, ran 1 branch
  PC 1: empty
  
  digraph callgraph {
    node [shape=box fontname="monospace"];
    n12 [label="intrinsics::add_with_overflow" tooltip="core::intrinsics::add_with_overflow::<i32>"];
    n28 [label="intrinsics::mul_with_overflow" tooltip="core::intrinsics::mul_with_overflow::<i32>"];
    n26 [label="stdio::_print" tooltip="std::io::stdio::_print"];
    n14 [label="callgraph::choose" tooltip="callgraph::choose"];
    n16 [label="callgraph::run" tooltip="callgraph::run"];
    n3 [label="num::checked_add_unsigned" tooltip="core::num::{i32}::checked_add_unsigned"];
    n0 [label="rt::new_display" tooltip="core::fmt::rt::{Argument::<'_>}::new_display::<'_, i32>"];
    n18 [label="collect::into_iter" tooltip="core::iter::traits::collect::impl_IntoIterator_for_T::into_iter::<Range::<i32>>"];
    n24 [label="option::unwrap_unchecked" tooltip="core::option::{Option::<_>}::unwrap_unchecked::<i32>"];
    n6 [label="callgraph::dec" tooltip="callgraph::dec"];
    n1 [label="non_null::from_ref" tooltip="core::ptr::non_null::{NonNull::<_>}::from_ref::<i32>"];
    n20 [label="callgraph::ping" tooltip="callgraph::ping"];
    n27 [label="fmt::new" tooltip="core::fmt::{Arguments::<'_>}::new::<'_, 12usize, 1usize>"];
    n4 [label="num::overflowing_add_unsigned" tooltip="core::num::{i32}::overflowing_add_unsigned"];
    n5 [label="intrinsics::unlikely" tooltip="core::intrinsics::unlikely"];
    n10 [label="range::spec_next" tooltip="core::iter::range::{impl RangeIteratorImpl for Range::<_>}::spec_next::<i32>"];
    n2 [label="non_null::cast" tooltip="core::ptr::non_null::{NonNull::<_>}::cast::<i32, ()>"];
    n9 [label="range::next" tooltip="core::iter::range::{impl Iterator for Range::<_>}::next::<i32>"];
    n22 [label="impls::lt" tooltip="core::cmp::impls::impl_PartialOrd_i32_for_i32::lt"];
    n23 [label="range::forward_unchecked" tooltip="core::iter::range::impl_Step_for_i32::forward_unchecked"];
    n17 [label="callgraph::limit" tooltip="callgraph::limit"];
    n25 [label="callgraph::main" tooltip="callgraph::main"];
    n7 [label="intrinsics::sub_with_overflow" tooltip="core::intrinsics::sub_with_overflow::<i32>"];
    n15 [label="callgraph::twice" tooltip="callgraph::twice"];
    n19 [label="callgraph::score" tooltip="callgraph::score"];
    n8 [label="non_null::as_ptr" tooltip="core::ptr::non_null::{NonNull::<_>}::as_ptr::<i32>"];
    n11 [label="num::overflowing_add" tooltip="core::num::{i32}::overflowing_add"];
    n21 [label="callgraph::pong" tooltip="callgraph::pong"];
    n13 [label="callgraph::inc" tooltip="callgraph::inc"];
    n0 -> n1;
    n0 -> n2;
    n3 -> n4;
    n3 -> n5;
    n6 -> n7;
    n2 -> n8;
    n9 -> n10;
    n11 -> n12;
    n13 -> n12;
    n14 -> n15;
    n14 -> n6;
    n14 -> n13;
    n16 -> n9;
    n16 -> n12;
    n16 -> n17;
    n16 -> n18;
    n16 -> n19;
    n20 -> n12;
    n20 -> n7;
    n20 -> n21;
    n4 -> n11;
    n10 -> n22;
    n10 -> n23;
    n23 -> n3;
    n23 -> n24;
    n25 -> n26;
    n25 -> n0;
    n25 -> n16;
    n25 -> n27;
    n15 -> n28;
    n19 -> n12;
    n19 -> n14;
    n19 -> n20;
    n21 -> n12;
    n21 -> n7;
    n21 -> n20;
  }

Check we trust addresses for pointer alignment
  $ soteria-rust exec assumed_align.rs
  Compiling... done in <time>
  => Running assumed_align::main...
  note: assumed_align::main: done in <time>, ran 2 branches
  PC 1: (0x0000000000000001 <=u V|1|) /\ (V|1| <=u 0x7ffffffffffffffb) /\
        (0b0 == extract[0-0](V|1|))
  PC 2: (0x0000000000000001 <=u V|1|) /\ (V|1| <=u 0x7ffffffffffffffb) /\
        (0b1 == extract[0-0](V|1|))
  
Check that nondet_raw for unions work
  $ soteria-rust exec union_nondet.rs
  Compiling... done in <time>
  => Running union_nondet::read_d0...
  note: union_nondet::read_d0: done in <time>, ran 1 branch
  PC 1: empty
  
Check we handle pattern types correctly
  $ soteria-rust exec pattern_types.rs
  Compiling... done in <time>
  => Running pattern_types::nonnull_ok...
  note: pattern_types::nonnull_ok: done in <time>, ran 1 branch
  PC 1: empty
  
  => Running pattern_types::nonnull...
  error: pattern_types::nonnull: found issues in <time>, errors in 1 branch (out of 2)
  bug: UB: Transmute: Value violates pattern type constraint in pattern_types::nonnull
      --> $RUSTLIB/library/core/src/ptr/non_null.rs:246:12
  246 |              transmute(ptr)
      |             ^^^^^^^^^^^^^^ Transmute
      --> $TESTCASE_ROOT/pattern_types.rs:12:24
   10 |  fn nonnull() {
      |  ----------- 1: Entry point
   11 |      let x: usize = soteria::nondet_bytes();
   12 |      let _ptr = unsafe { NonNull::new_unchecked(x as *mut i32) };
      |                         ------------------------------------- 2: Call trace
  PC 1: (0x0000000000000000 == V|1|) /\ (0x0000000000000000 == V|1|)
  
  => Running pattern_types::nonzero_ok...
  note: pattern_types::nonzero_ok: done in <time>, ran 1 branch
  PC 1: empty
  
  => Running pattern_types::nonzero_isize...
  error: pattern_types::nonzero_isize: found issues in <time>, errors in 1 branch (out of 2)
  bug: UB: Transmute: Value violates pattern type constraint in pattern_types::nonzero_isize
      --> $TESTCASE_ROOT/pattern_types.rs:25:23
   21 |  fn nonzero_isize() {
      |  ----------------- 1: Entry point
      .  
   25 |      let _nz = unsafe { std::mem::transmute::<isize, NonZero<isize>>(x) };
      |                        ^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^ Transmute
  PC 1: (0x0000000000000000 == V|1|) /\ (0x0000000000000000 == V|1|)
  
  [1]

Test that it's UB to write to a const (regardless of aliasing checks), and that we don't detect const refs as leaks
  $ soteria-rust exec write_to_const.rs  --ignore-aliasing
  Compiling... done in <time>
  => Running write_to_const::write_to_const...
  error: write_to_const::write_to_const: found issues in <time>, errors in 1 branch (out of 1)
  bug: Write to read-only location in write_to_const::write_to_const
      --> $TESTCASE_ROOT/write_to_const.rs:6:13
    4 |  fn write_to_const() {
      |  ------------------ 1: Entry point
    5 |      let ptr = REF as *const u8 as *mut u8;
    6 |      unsafe { *ptr = 67 };
      |              ^^^^^^^^^ Memory store
  PC 1: empty
  
  => Running write_to_const::write_to_str...
  error: write_to_const::write_to_str: found issues in <time>, errors in 1 branch (out of 1)
  bug: Write to read-only location in write_to_const::write_to_str
      --> $TESTCASE_ROOT/write_to_const.rs:12:13
   10 |  fn write_to_str() {
      |  ---------------- 1: Entry point
   11 |      let ptr = "hello" as *const str as *mut u8;
   12 |      unsafe { *ptr = 67 };
      |              ^^^^^^^^^ Memory store
  PC 1: empty
  
  [1]

Test that freeing a local variable with the heap allocator is UB
  $ soteria-rust exec stack_free.rs
  Compiling... done in <time>
  => Running stack_free::box_from_local...
  error: stack_free::box_from_local: found issues in <time>, errors in 1 branch (out of 1)
  bug: Invalid free in stack_free::box_from_local
       --> $RUSTLIB/library/alloc/src/alloc.rs:204:13
   204 |        unsafe { __rust_dealloc(ptr, layout.size(), layout.alignment()) }
       |                ^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^
       |                |
       |                Freeing memory
       |                9: Call trace
       .    
   353 |                unsafe { dealloc_nonnull(ptr, layout) }
       |                        ---------------------------- 8: Call trace
       .    
   467 |        const unsafe fn deallocate_impl(&self, ptr: NonNull<u8>, layout: Layout) {
   468 | /          core::intrinsics::const_eval_select(
   469 | |              (ptr, layout),
   470 | |              Global::deallocate_impl_const,
   471 | |              Global::deallocate_impl_runtime,
   472 | |          )
       | \---------' 7: Call trace
   473 |        }
       .    
   587 |            unsafe { self.deallocate_impl(ptr, layout) }
       |                    --------------------------------- 6: Call trace
       --> $RUSTLIB/library/alloc/src/boxed.rs:2142:16
  2142 |                    self.1.deallocate(From::from(ptr.cast()), layout);
       |                   ------------------------------------------------- 5: Call trace
       --> $RUSTLIB/library/core/src/mem/mod.rs:1051:1
  1051 |    }
       |    - 3: Call trace
       --> $RUSTLIB/library/core/src/ptr/mod.rs:853:1
   852 |    #[lang = "drop_glue"]
   853 | /  pub(crate) const unsafe fn drop_glue<T: PointeeSized>(_: &mut T)
   854 | |  where
   855 | |      T: [const] Destruct,
       | \------------------------' 4: Call trace
   856 |    {
       --> $TESTCASE_ROOT/stack_free.rs:5:13
     2 |    fn box_from_local() {
       |    ------------------ 1: Entry point
       .    
     5 |        unsafe { drop(Box::from_raw(p)) };
       |                ---------------------- 2: Call trace
  PC 1: empty
  
  [1]

Ensure we implement the caller_location intrinsic correctly; this used to cause a null pointer deref, rather than a proper panic from the handler.
  $ soteria-rust exec unreachable.rs
  Compiling... done in <time>
  => Running unreachable::main...
  error: unreachable::main: found issues in <time>, errors in 1 branch (out of 1)
  error: Panic in unreachable::main
      --> $RUSTLIB/library/core/src/panicking.rs:242:4
  242 |      panic_fmt(format_args!("internal error: entered unreachable code: {}", *x));
      |     ^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^
      |     |
      |     Triggering operation
      |     3: Call trace
      --> $TESTCASE_ROOT/unreachable.rs:2:4
    1 |  fn main() {
      |  -------- 1: Entry point
    2 |      unreachable!("This should not be a null pointer deref!");
      |     -------------------------------------------------------- 2: Call trace
  PC 1: empty
  
  [1]

Boolean BitOr must not be assumed true; both operands can be false (issue #376).
  $ soteria-rust exec bool_or.rs
  Compiling... done in <time>
  => Running bool_or::main...
  error: bool_or::main: found issues in <time>, errors in 1 branch (out of 2)
  error: Panic: assertion failed: output in bool_or::main
      --> $TESTCASE_ROOT/bool_or.rs:5:4
    1 |  fn main() {
      |  -------- 1: Entry point
      .  
    5 |      assert!(output);
      |     ^^^^^^^^^^^^^^^
      |     |
      |     Triggering operation
      |     2: Call trace
  PC 1: (0x00 == V|1|) /\ (0x00 == V|2|) /\ (0x00 == V|1|) /\ (0x00 == V|2|)
  
  [1]

Test that allocating a box only requires two heap allocation (thanks to the store optimisation): one for the contents of the box, and one for the box that we pass to the drop glue.
FIXME: now that named consts are globals, there is in fact a third allocation: the one for <i32 as SizedTypeProperties>::LAYOUT. We should extend the store optimisation to handle globals; in particular we have a guarantee they can't be written to, so it's likely the optimisation will perform really well.
  $ soteria-rust exec box.rs --stats stats.json && check_stat stats.json soteria-rust.allocs 2
  Compiling... done in <time>
  => Running box::main...
  note: box::main: done in <time>, ran 1 branch
  PC 1: ((V|1| ++ 0b00) <u 0x7ffffffffffffffb) /\
        (0x0000000000000004 <=u (V|1| ++ 0b00)) /\
        (0b00000000000000000000000000000000000000000000000000000000000001 <=u V|1|)
  
  check_stat: expected '2', got '10' for soteria-rust.allocs
  [1]

Test that taking a reference to a ZST doesn't allocate it on the heap; the reference is a dangling pointer, so the value stays in the store.
  $ soteria-rust exec zst_ref.rs --stats stats.json && check_stat stats.json soteria-rust.allocs 0
  Compiling... done in <time>
  => Running zst_ref::main...
  note: zst_ref::main: done in <time>, ran 1 branch
  PC 1: empty
  
Test that indexing arrays with a constant index does not allocate; the value is updated in place in the store.
  $ soteria-rust exec store_struct.rs --stats stats.json && check_stat stats.json soteria-rust.allocs 0
  Compiling... done in <time>
  => Running store_struct::main...
  note: store_struct::main: done in <time>, ran 1 branch
  PC 1: empty
  
Test that reading the metadata of a store-hosted pointer does not allocate; the pointer stays in the store.
  $ soteria-rust exec ptr_metadata.rs --stats stats.json && check_stat stats.json soteria-rust.allocs 0
  Compiling... done in <time>
  => Running ptr_metadata::main...
  note: ptr_metadata::main: done in <time>, ran 1 branch
  PC 1: empty
  
Test we can use ptr::metadata to get the metadata of a trait object; this used to crash
  $ soteria-rust exec ptr_dyn_metadata.rs
  Compiling... done in <time>
  => Running ptr_dyn_metadata::main...
  note: ptr_dyn_metadata::main: done in <time>, ran 1 branch
  PC 1: empty
  
Test calls through vtables, which Charon reads with VTableLookup
  $ soteria-rust exec dyn_call.rs --frontend charon
  Compiling... done in <time>
  => Running dyn_call::dyn_ref...
  note: dyn_call::dyn_ref: done in <time>, ran 1 branch
  PC 1: empty
  
  => Running dyn_call::dyn_box...
  note: dyn_call::dyn_box: done in <time>, ran 1 branch
  PC 1: empty
  
  => Running dyn_call::dyn_wrong...
  error: dyn_call::dyn_wrong: found issues in <time>, errors in 1 branch (out of 1)
  error: Panic: assertion failed: bird.legs() == 4 in dyn_call::dyn_wrong
      --> dyn_call.rs:45:4
   42 |    #[soteria::test]
   43 | /  fn dyn_wrong() {
   44 | |      let bird: &dyn Animal = &Bird;
   45 | |      assert!(bird.legs() == 4);
      | |     ^^^^^^^^^^^^^^^^^^^^^^^^^
      | |     |
      | |     Triggering operation
      | |     2: Call trace
      | \--------------------------------' 1: Entry point
   46 |    }
  PC 1: empty
  
  [1]

  $ soteria-rust exec nonnull.rs --stats stats.json && check_stat stats.json soteria-rust.decayed_pointers 0
  Compiling... done in <time>
  => Running nonnull::match_niched_enums...
  note: nonnull::match_niched_enums: done in <time>, ran 1 branch
  PC 1: ((V|1| ++ 0b000) <u 0x7ffffffffffffff7) /\
        (0x0000000000000008 <=u (V|1| ++ 0b000)) /\
        (((0x0000000000000008 +ck (V|1| ++ 0b000)) <=u (V|2| ++ 0b000)) || ((0x0000000000000008 +ck (V|2| ++ 0b000)) <=u (V|1| ++ 0b000))) /\
        distinct((V|1| ++ 0b000), (V|2| ++ 0b000)) /\
        ((V|2| ++ 0b000) <u 0x7ffffffffffffff7) /\
        (0x0000000000000008 <=u (V|2| ++ 0b000)) /\
        (0b0000000000000000000000000000000000000000000000000000000000001 <=u V|1|) /\
        (0b0000000000000000000000000000000000000000000000000000000000001 <=u V|2|)
  
  => Running nonnull::null_is_none...
  note: nonnull::null_is_none: done in <time>, ran 1 branch
  PC 1: empty
  
  => Running nonnull::niche_ok...
  note: nonnull::niche_ok: done in <time>, ran 1 branch
  PC 1: ((V|1| ++ 0b000) <u 0x7ffffffffffffff7) /\
        (0x0000000000000008 <=u (V|1| ++ 0b000)) /\
        (0b0000000000000000000000000000000000000000000000000000000000001 <=u V|1|)
  
  => Running nonnull::niche_err...
  note: nonnull::niche_err: done in <time>, ran 1 branch
  PC 1: empty
  
  => Running nonnull::transmuted_discriminant...
  note: nonnull::transmuted_discriminant: done in <time>, ran 2 branches
  PC 1: (0x0000000000000000 == V|1|) /\ (0x0000000000000000 == V|1|)
  PC 2: (0x0000000000000001 <=u V|1|)
  
  check_stat: expected '0', got '3' for soteria-rust.decayed_pointers
  [1]
  $ soteria-rust exec btreeset_small.rs --stats stats.json && check_stat stats.json soteria-rust.decayed_pointers 0
  Compiling... done in <time>
  => Running btreeset_small::test_treeset_is_ordered...
  note: btreeset_small::test_treeset_is_ordered: done in <time>, ran 3 branches
  PC 1: ((V|1| ++ 0b00) <u 0x7ffffffffffffff7) /\
        (0x0000000000000004 <=u (V|1| ++ 0b00)) /\ (V|3| <u V|2|) /\
        (((0x0000000000000008 +ck (V|1| ++ 0b00)) <=u (V|4| ++ 0b000)) || ((0x0000000000000038 +ck (V|4| ++ 0b000)) <=u (V|1| ++ 0b00))) /\
        distinct((V|1| ++ 0b00), (V|4| ++ 0b000)) /\
        ((V|4| ++ 0b000) <u 0x7fffffffffffffc7) /\
        (0x0000000000000008 <=u (V|4| ++ 0b000)) /\
        (((0x0000000000000008 +ck (V|1| ++ 0b00)) <=u (V|5| ++ 0b00)) || ((0x0000000000000008 +ck (V|5| ++ 0b00)) <=u (V|1| ++ 0b00))) /\
        (((0x0000000000000038 +ck (V|4| ++ 0b000)) <=u (V|5| ++ 0b00)) || ((0x0000000000000008 +ck (V|5| ++ 0b00)) <=u (V|4| ++ 0b000))) /\
        distinct((V|1| ++ 0b00), (V|4| ++ 0b000), (V|5| ++ 0b00)) /\
        ((V|5| ++ 0b00) <u 0x7ffffffffffffff7) /\
        (0x0000000000000004 <=u (V|5| ++ 0b00)) /\
        (((0x0000000000000008 +ck (V|5| ++ 0b00)) <=u (V|6| ++ 0b00)) || ((0x0000000000000008 +ck (V|6| ++ 0b00)) <=u (V|5| ++ 0b00))) /\
        (((0x0000000000000008 +ck (V|1| ++ 0b00)) <=u (V|6| ++ 0b00)) || ((0x0000000000000008 +ck (V|6| ++ 0b00)) <=u (V|1| ++ 0b00))) /\
        (((0x0000000000000038 +ck (V|4| ++ 0b000)) <=u (V|6| ++ 0b00)) || ((0x0000000000000008 +ck (V|6| ++ 0b00)) <=u (V|4| ++ 0b000))) /\
        distinct((V|1| ++ 0b00), (V|4| ++ 0b000), (V|5| ++ 0b00),
       (V|6| ++ 0b00)) /\ ((V|6| ++ 0b00) <u 0x7ffffffffffffff7) /\
        (0x0000000000000004 <=u (V|6| ++ 0b00)) /\
        (0b00000000000000000000000000000000000000000000000000000000000001 <=u V|1|) /\
        (0b0000000000000000000000000000000000000000000000000000000000001 <=u V|4|) /\
        (0b00000000000000000000000000000000000000000000000000000000000001 <=u V|5|) /\
        (0b00000000000000000000000000000000000000000000000000000000000001 <=u V|6|)
  PC 2: ((V|1| ++ 0b00) <u 0x7ffffffffffffff7) /\
        (0x0000000000000004 <=u (V|1| ++ 0b00)) /\ (V|2| <=u V|3|) /\
        (((0x0000000000000008 +ck (V|1| ++ 0b00)) <=u (V|4| ++ 0b000)) || ((0x0000000000000038 +ck (V|4| ++ 0b000)) <=u (V|1| ++ 0b00))) /\
        distinct((V|1| ++ 0b00), (V|4| ++ 0b000)) /\
        ((V|4| ++ 0b000) <u 0x7fffffffffffffc7) /\
        (0x0000000000000008 <=u (V|4| ++ 0b000)) /\ (V|2| != V|3|) /\
        (((0x0000000000000008 +ck (V|1| ++ 0b00)) <=u (V|5| ++ 0b00)) || ((0x0000000000000008 +ck (V|5| ++ 0b00)) <=u (V|1| ++ 0b00))) /\
        (((0x0000000000000038 +ck (V|4| ++ 0b000)) <=u (V|5| ++ 0b00)) || ((0x0000000000000008 +ck (V|5| ++ 0b00)) <=u (V|4| ++ 0b000))) /\
        distinct((V|1| ++ 0b00), (V|4| ++ 0b000), (V|5| ++ 0b00)) /\
        ((V|5| ++ 0b00) <u 0x7ffffffffffffff7) /\
        (0x0000000000000004 <=u (V|5| ++ 0b00)) /\
        (((0x0000000000000008 +ck (V|5| ++ 0b00)) <=u (V|6| ++ 0b00)) || ((0x0000000000000008 +ck (V|6| ++ 0b00)) <=u (V|5| ++ 0b00))) /\
        (((0x0000000000000008 +ck (V|1| ++ 0b00)) <=u (V|6| ++ 0b00)) || ((0x0000000000000008 +ck (V|6| ++ 0b00)) <=u (V|1| ++ 0b00))) /\
        (((0x0000000000000038 +ck (V|4| ++ 0b000)) <=u (V|6| ++ 0b00)) || ((0x0000000000000008 +ck (V|6| ++ 0b00)) <=u (V|4| ++ 0b000))) /\
        distinct((V|1| ++ 0b00), (V|4| ++ 0b000), (V|5| ++ 0b00),
       (V|6| ++ 0b00)) /\ ((V|6| ++ 0b00) <u 0x7ffffffffffffff7) /\
        (0x0000000000000004 <=u (V|6| ++ 0b00)) /\
        (0b00000000000000000000000000000000000000000000000000000000000001 <=u V|1|) /\
        (0b0000000000000000000000000000000000000000000000000000000000001 <=u V|4|) /\
        (0b00000000000000000000000000000000000000000000000000000000000001 <=u V|5|) /\
        (0b00000000000000000000000000000000000000000000000000000000000001 <=u V|6|)
  PC 3: ((V|1| ++ 0b00) <u 0x7ffffffffffffff7) /\
        (0x0000000000000004 <=u (V|1| ++ 0b00)) /\ (V|2| <=u V|3|) /\
        (((0x0000000000000008 +ck (V|1| ++ 0b00)) <=u (V|4| ++ 0b000)) || ((0x0000000000000038 +ck (V|4| ++ 0b000)) <=u (V|1| ++ 0b00))) /\
        distinct((V|1| ++ 0b00), (V|4| ++ 0b000)) /\
        ((V|4| ++ 0b000) <u 0x7fffffffffffffc7) /\
        (0x0000000000000008 <=u (V|4| ++ 0b000)) /\
        (((0x0000000000000008 +ck (V|1| ++ 0b00)) <=u (V|5| ++ 0b00)) || ((0x0000000000000004 +ck (V|5| ++ 0b00)) <=u (V|1| ++ 0b00))) /\
        (((0x0000000000000038 +ck (V|4| ++ 0b000)) <=u (V|5| ++ 0b00)) || ((0x0000000000000004 +ck (V|5| ++ 0b00)) <=u (V|4| ++ 0b000))) /\
        distinct((V|1| ++ 0b00), (V|4| ++ 0b000), (V|5| ++ 0b00)) /\
        ((V|5| ++ 0b00) <u 0x7ffffffffffffffb) /\
        (0x0000000000000004 <=u (V|5| ++ 0b00)) /\
        (((0x0000000000000004 +ck (V|5| ++ 0b00)) <=u (V|6| ++ 0b00)) || ((0x0000000000000004 +ck (V|6| ++ 0b00)) <=u (V|5| ++ 0b00))) /\
        (((0x0000000000000008 +ck (V|1| ++ 0b00)) <=u (V|6| ++ 0b00)) || ((0x0000000000000004 +ck (V|6| ++ 0b00)) <=u (V|1| ++ 0b00))) /\
        (((0x0000000000000038 +ck (V|4| ++ 0b000)) <=u (V|6| ++ 0b00)) || ((0x0000000000000004 +ck (V|6| ++ 0b00)) <=u (V|4| ++ 0b000))) /\
        distinct((V|1| ++ 0b00), (V|4| ++ 0b000), (V|5| ++ 0b00),
       (V|6| ++ 0b00)) /\ ((V|6| ++ 0b00) <u 0x7ffffffffffffffb) /\
        (0x0000000000000004 <=u (V|6| ++ 0b00)) /\
        (0b00000000000000000000000000000000000000000000000000000000000001 <=u V|1|) /\
        (0b0000000000000000000000000000000000000000000000000000000000001 <=u V|4|) /\
        (0b00000000000000000000000000000000000000000000000000000000000001 <=u V|5|) /\
        (0b00000000000000000000000000000000000000000000000000000000000001 <=u V|6|) /\
        (V|2| == V|3|)
  
  check_stat: expected '0', got '9' for soteria-rust.decayed_pointers
  [1]

Pointers are compared by their addresses. Two pointer with equal addresses
but different provenance should be decayed, compared, and checked to be equal
successfuly.
  $ soteria-rust exec ptr_diff_prov.rs
  Compiling... done in <time>
  => Running ptr_diff_prov::diff_prov_same_address...
  note: ptr_diff_prov::diff_prov_same_address: done in <time>, ran 1 branch
  PC 1: (((0x0000000000000001 +ck V|1|) <=u V|2|) || ((0x0000000000000001 +ck V|2|) <=u V|1|)) /\
        distinct(V|1-2|) /\ (0x0000000000000001 <=u V|1|) /\
        (V|1| <=u 0x7ffffffffffffffd) /\ (0x0000000000000001 <=u V|2|) /\
        (V|2| <=u 0x7ffffffffffffffd)
  
  => Running ptr_diff_prov::one_prov_one_no_prove_same_address...
  note: ptr_diff_prov::one_prov_one_no_prove_same_address: done in <time>, ran 1 branch
  PC 1: ((V|1| ++ 0b000) <u 0x7ffffffffffffff7) /\
        (0x0000000000000008 <=u (V|1| ++ 0b000))
  
Test calls to FnOnce trait objects.
  $ soteria-rust exec box_fnonce.rs
  Compiling... done in <time>
  => Running box_fnonce::main...
  note: box_fnonce::main: done in <time>, ran 1 branch
  PC 1: ((V|1| ++ 0b000) <u 0x7ffffffffffffff7) /\
        (0x0000000000000008 <=u (V|1| ++ 0b000)) /\
        (((0x0000000000000008 +ck (V|1| ++ 0b000)) <=u (V|2| ++ 0b00)) || ((0x0000000000000004 +ck (V|2| ++ 0b00)) <=u (V|1| ++ 0b000))) /\
        distinct((V|1| ++ 0b000), (V|2| ++ 0b00)) /\
        ((V|2| ++ 0b00) <u 0x7ffffffffffffffb) /\
        (0x0000000000000004 <=u (V|2| ++ 0b00)) /\
        (((0x0000000000000008 +ck (V|1| ++ 0b000)) <=u (V|3| ++ 0b00)) || ((0x0000000000000004 +ck (V|3| ++ 0b00)) <=u (V|1| ++ 0b000))) /\
        (((0x0000000000000004 +ck (V|2| ++ 0b00)) <=u (V|3| ++ 0b00)) || ((0x0000000000000004 +ck (V|3| ++ 0b00)) <=u (V|2| ++ 0b00))) /\
        distinct((V|1| ++ 0b000), (V|2| ++ 0b00), (V|3| ++ 0b00)) /\
        ((V|3| ++ 0b00) <u 0x7ffffffffffffffb) /\
        (0x0000000000000004 <=u (V|3| ++ 0b00)) /\
        (0b0000000000000000000000000000000000000000000000000000000000001 <=u V|1|) /\
        (0b00000000000000000000000000000000000000000000000000000000000001 <=u V|2|) /\
        (0b00000000000000000000000000000000000000000000000000000000000001 <=u V|3|)
  
Test the atomic read-modify-write intrinsics (fetch_and/or/xor/nand/sub/min/max), on both integers and pointers.
  $ soteria-rust exec atomics.rs
  Compiling... done in <time>
  => Running atomics::bitwise...
  warning: An atomic intrinsic was encountered; it will be executed as sequential code
  note: atomics::bitwise: done in <time>, ran 1 branch
  PC 1: empty
  
  => Running atomics::min_max_sub...
  note: atomics::min_max_sub: done in <time>, ran 1 branch
  PC 1: empty
  
  => Running atomics::pointer...
  note: atomics::pointer: done in <time>, ran 1 branch
  PC 1: empty
  
Test a pointer constant into a larger, over-aligned allocation (à la hashbrown's
Group::static_empty); the allocation must keep its full size and alignment.
  $ soteria-rust exec oversized_const_alloc.rs
  Compiling... done in <time>
  => Running oversized_const_alloc::main...
  note: oversized_const_alloc::main: done in <time>, ran 1 branch
  PC 1: empty
  
Test a field access through a pointer derived from ptr.sub with a symbolic index; used to error
  $ soteria-rust exec ptr_sub_field.rs
  Compiling... done in <time>
  => Running ptr_sub_field::main...
  note: ptr_sub_field::main: done in <time>, ran 4 branches
  PC 1: !((0x0000000000000000 -s_ovf (0x0000000000000001 +cku (V|1| & 0x0000000000000003)))) /\
        (0x0000000000000002 <=u ((0xfffffffffffffffe *cks (0x0000000000000001 +cku (V|1| & 0x0000000000000003))) +cks 0x0000000000000009)) /\
        (0x0000000000000004 <=u ((0xfffffffffffffffe *cks (0x0000000000000001 +cku (V|1| & 0x0000000000000003))) +cks 0x0000000000000009)) /\
        (0x0000000000000006 <=u ((0xfffffffffffffffe *cks (0x0000000000000001 +cku (V|1| & 0x0000000000000003))) +cks 0x0000000000000009)) /\
        (((0xfffffffffffffffe *cks (0x0000000000000001 +cku (V|1| & 0x0000000000000003))) +cks 0x0000000000000009) <u 0x0000000000000008) /\
        (0x0000000000000000 == (V|1| & 0x0000000000000003))
  PC 2: !((0x0000000000000000 -s_ovf (0x0000000000000001 +cku (V|1| & 0x0000000000000003)))) /\
        (0x0000000000000000 != (V|1| & 0x0000000000000003)) /\
        (((0xfffffffffffffffe *cks (0x0000000000000001 +cku (V|1| & 0x0000000000000003))) +cks 0x0000000000000009) <u 0x0000000000000002) /\
        (0x0000000000000003 <=u (V|1| & 0x0000000000000003)) /\
        (0b11 == extract[0-1](V|1|))
  PC 3: !((0x0000000000000000 -s_ovf (0x0000000000000001 +cku (V|1| & 0x0000000000000003)))) /\
        (0x0000000000000000 != (V|1| & 0x0000000000000003)) /\
        (0x0000000000000002 <=u ((0xfffffffffffffffe *cks (0x0000000000000001 +cku (V|1| & 0x0000000000000003))) +cks 0x0000000000000009)) /\
        (((0xfffffffffffffffe *cks (0x0000000000000001 +cku (V|1| & 0x0000000000000003))) +cks 0x0000000000000009) <u 0x0000000000000004) /\
        (0x0000000000000002 <=u (V|1| & 0x0000000000000003)) /\
        (extract[0-1](V|1|) == 0b10)
  PC 4: !((0x0000000000000000 -s_ovf (0x0000000000000001 +cku (V|1| & 0x0000000000000003)))) /\
        (0x0000000000000000 != (V|1| & 0x0000000000000003)) /\
        (0x0000000000000002 <=u ((0xfffffffffffffffe *cks (0x0000000000000001 +cku (V|1| & 0x0000000000000003))) +cks 0x0000000000000009)) /\
        (0x0000000000000004 <=u ((0xfffffffffffffffe *cks (0x0000000000000001 +cku (V|1| & 0x0000000000000003))) +cks 0x0000000000000009)) /\
        (((0xfffffffffffffffe *cks (0x0000000000000001 +cku (V|1| & 0x0000000000000003))) +cks 0x0000000000000009) <u 0x0000000000000006) /\
        (0x0000000000000001 <=u (V|1| & 0x0000000000000003)) /\
        (0b01 == extract[0-1](V|1|))
  
Test the SIMD intrinsics used by hashbrown's NEON control group.
  $ soteria-rust exec simd.rs --target aarch64-apple-darwin
  Compiling... done in <time>
  => Running simd::main...
  note: simd::main: done in <time>, ran 1 branch
  PC 1: empty
  
Test a HashMap with concrete keys (insert/get/len) and a symbolic key. The
stubbed (constant) hasher keeps bucket indices concrete even for the symbolic
key, so the only branch is its equality with the concrete entry.
  $ soteria-rust exec hashmap.rs --target aarch64-apple-darwin
  Compiling... done in <time>
  => Running hashmap::main...
  warning: std::sys::random::hashmap_random_keys was stubbed to constant random keys, to avoid path explosion. This is an under-approximation, some paths may be missed.
  warning: std::hash::BuildHasher::hash_one was stubbed to always hash to 0, to avoid path explosion. This is an under-approximation, some paths may be missed.
  note: hashmap::main: done in <time>, ran 2 branches
  PC 1: ((V|1| ++ 0b000) <u 0x7fffffffffffffe7) /\
        (0x0000000000000008 <=u (V|1| ++ 0b000)) /\
        (((0x0000000000000018 +ck (V|1| ++ 0b000)) <=u (V|2| ++ 0b000)) || ((0x000000000000002c +ck (V|2| ++ 0b000)) <=u (V|1| ++ 0b000))) /\
        distinct((V|1| ++ 0b000), (V|2| ++ 0b000)) /\
        ((V|2| ++ 0b000) <u 0x7fffffffffffffd3) /\
        (0x0000000000000008 <=u (V|2| ++ 0b000)) /\
        (((0x0000000000000018 +ck (V|1| ++ 0b000)) <=u (V|4| ++ 0b000)) || ((0x000000000000002c +ck (V|4| ++ 0b000)) <=u (V|1| ++ 0b000))) /\
        (((0x000000000000002c +ck (V|2| ++ 0b000)) <=u (V|4| ++ 0b000)) || ((0x000000000000002c +ck (V|4| ++ 0b000)) <=u (V|2| ++ 0b000))) /\
        distinct((V|1| ++ 0b000), (V|2| ++ 0b000), (V|4| ++ 0b000)) /\
        ((V|4| ++ 0b000) <u 0x7fffffffffffffd3) /\
        (0x0000000000000008 <=u (V|4| ++ 0b000)) /\
        (0b0000000000000000000000000000000000000000000000000000000000001 <=u V|1|) /\
        (0b0000000000000000000000000000000000000000000000000000000000001 <=u V|2|) /\
        (0x00000007 == V|3|) /\
        (0b0000000000000000000000000000000000000000000000000000000000001 <=u V|4|) /\
        (0x00000007 == V|3|)
  PC 2: ((V|1| ++ 0b000) <u 0x7fffffffffffffe7) /\
        (0x0000000000000008 <=u (V|1| ++ 0b000)) /\
        (((0x0000000000000018 +ck (V|1| ++ 0b000)) <=u (V|2| ++ 0b000)) || ((0x000000000000002c +ck (V|2| ++ 0b000)) <=u (V|1| ++ 0b000))) /\
        distinct((V|1| ++ 0b000), (V|2| ++ 0b000)) /\
        ((V|2| ++ 0b000) <u 0x7fffffffffffffd3) /\
        (0x0000000000000008 <=u (V|2| ++ 0b000)) /\
        (((0x0000000000000018 +ck (V|1| ++ 0b000)) <=u (V|4| ++ 0b000)) || ((0x000000000000002c +ck (V|4| ++ 0b000)) <=u (V|1| ++ 0b000))) /\
        (((0x000000000000002c +ck (V|2| ++ 0b000)) <=u (V|4| ++ 0b000)) || ((0x000000000000002c +ck (V|4| ++ 0b000)) <=u (V|2| ++ 0b000))) /\
        distinct((V|1| ++ 0b000), (V|2| ++ 0b000), (V|4| ++ 0b000)) /\
        ((V|4| ++ 0b000) <u 0x7fffffffffffffd3) /\
        (0x0000000000000008 <=u (V|4| ++ 0b000)) /\
        (0b0000000000000000000000000000000000000000000000000000000000001 <=u V|1|) /\
        (0b0000000000000000000000000000000000000000000000000000000000001 <=u V|2|) /\
        (0x00000007 != V|3|) /\
        (0b0000000000000000000000000000000000000000000000000000000000001 <=u V|4|)
  
  $ soteria-rust exec hashmap.rs --target x86_64-unknown-linux-gnu
  Compiling... done in <time>
  => Running hashmap::main...
  warning: std::sys::random::hashmap_random_keys was stubbed to constant random keys, to avoid path explosion. This is an under-approximation, some paths may be missed.
  warning: std::hash::BuildHasher::hash_one was stubbed to always hash to 0, to avoid path explosion. This is an under-approximation, some paths may be missed.
  note: hashmap::main: done in <time>, ran 2 branches
  PC 1: ((V|1| ++ 0b000) <u 0x7fffffffffffffe7) /\
        (0x0000000000000008 <=u (V|1| ++ 0b000)) /\
        (((0x0000000000000018 +ck (V|1| ++ 0b000)) <=u (V|2| ++ 0b000)) || ((0x000000000000002c +ck (V|2| ++ 0b000)) <=u (V|1| ++ 0b000))) /\
        distinct((V|1| ++ 0b000), (V|2| ++ 0b000)) /\
        ((V|2| ++ 0b000) <u 0x7fffffffffffffd3) /\
        (0x0000000000000008 <=u (V|2| ++ 0b000)) /\
        (((0x0000000000000018 +ck (V|1| ++ 0b000)) <=u (V|4| ++ 0b000)) || ((0x000000000000002c +ck (V|4| ++ 0b000)) <=u (V|1| ++ 0b000))) /\
        (((0x000000000000002c +ck (V|2| ++ 0b000)) <=u (V|4| ++ 0b000)) || ((0x000000000000002c +ck (V|4| ++ 0b000)) <=u (V|2| ++ 0b000))) /\
        distinct((V|1| ++ 0b000), (V|2| ++ 0b000), (V|4| ++ 0b000)) /\
        ((V|4| ++ 0b000) <u 0x7fffffffffffffd3) /\
        (0x0000000000000008 <=u (V|4| ++ 0b000)) /\
        (0b0000000000000000000000000000000000000000000000000000000000001 <=u V|1|) /\
        (0b0000000000000000000000000000000000000000000000000000000000001 <=u V|2|) /\
        (0x00000007 == V|3|) /\
        (0b0000000000000000000000000000000000000000000000000000000000001 <=u V|4|) /\
        (0x00000007 == V|3|)
  PC 2: ((V|1| ++ 0b000) <u 0x7fffffffffffffe7) /\
        (0x0000000000000008 <=u (V|1| ++ 0b000)) /\
        (((0x0000000000000018 +ck (V|1| ++ 0b000)) <=u (V|2| ++ 0b000)) || ((0x000000000000002c +ck (V|2| ++ 0b000)) <=u (V|1| ++ 0b000))) /\
        distinct((V|1| ++ 0b000), (V|2| ++ 0b000)) /\
        ((V|2| ++ 0b000) <u 0x7fffffffffffffd3) /\
        (0x0000000000000008 <=u (V|2| ++ 0b000)) /\
        (((0x0000000000000018 +ck (V|1| ++ 0b000)) <=u (V|4| ++ 0b000)) || ((0x000000000000002c +ck (V|4| ++ 0b000)) <=u (V|1| ++ 0b000))) /\
        (((0x000000000000002c +ck (V|2| ++ 0b000)) <=u (V|4| ++ 0b000)) || ((0x000000000000002c +ck (V|4| ++ 0b000)) <=u (V|2| ++ 0b000))) /\
        distinct((V|1| ++ 0b000), (V|2| ++ 0b000), (V|4| ++ 0b000)) /\
        ((V|4| ++ 0b000) <u 0x7fffffffffffffd3) /\
        (0x0000000000000008 <=u (V|4| ++ 0b000)) /\
        (0b0000000000000000000000000000000000000000000000000000000000001 <=u V|1|) /\
        (0b0000000000000000000000000000000000000000000000000000000000001 <=u V|2|) /\
        (0x00000007 != V|3|) /\
        (0b0000000000000000000000000000000000000000000000000000000000001 <=u V|4|)
  
Test destructors run when reached through `ptr::drop_in_place`.
  $ soteria-rust exec drop_in_place.rs
  Compiling... done in <time>
  => Running drop_in_place::main...
  note: drop_in_place::main: done in <time>, ran 1 branch
  PC 1: empty
  
Test that a constant is allocated with the alignment of its value
  $ soteria-rust exec const_ref_align.rs
  Compiling... done in <time>
  => Running const_ref_align::main...
  note: const_ref_align::main: done in <time>, ran 1 branch
  PC 1: empty
  

Test that pointer offsets stay within the allocation, unless they wrap
  $ soteria-rust exec ptr_offset.rs
  Compiling... done in <time>
  => Running ptr_offset::add_in_bounds...
  note: ptr_offset::add_in_bounds: done in <time>, ran 1 branch
  PC 1: empty
  
  => Running ptr_offset::add_out_of_bounds...
  error: ptr_offset::add_out_of_bounds: found issues in <time>, errors in 1 branch (out of 1)
  bug: Dangling pointer in ptr_offset::add_out_of_bounds
      --> $RUSTLIB/library/core/src/ptr/const_ptr.rs:879:17
  879 |          unsafe { intrinsics::offset(self, count) }
      |                  ^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^ Pointer offset
      --> $TESTCASE_ROOT/ptr_offset.rs:17:21
   14 |  fn add_out_of_bounds() {
      |  --------------------- 1: Entry point
      .  
   17 |      let _ = unsafe { p.add(4) };
      |                      -------- 2: Call trace
  PC 1: empty
  
  => Running ptr_offset::wrapping_add_out_of_bounds...
  note: ptr_offset::wrapping_add_out_of_bounds: done in <time>, ran 1 branch
  PC 1: empty
  
  => Running ptr_offset::sub_out_of_bounds...
  error: ptr_offset::sub_out_of_bounds: found issues in <time>, errors in 1 branch (out of 1)
  bug: Dangling pointer in ptr_offset::sub_out_of_bounds
      --> $RUSTLIB/library/core/src/ptr/const_ptr.rs:966:21
  966 |              unsafe { intrinsics::offset(self, intrinsics::unchecked_sub(0, count as isize)) }
      |                      ^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^ Pointer offset
      --> $TESTCASE_ROOT/ptr_offset.rs:34:21
   31 |  fn sub_out_of_bounds() {
      |  --------------------- 1: Entry point
      .  
   34 |      let _ = unsafe { p.sub(1) };
      |                      -------- 2: Call trace
  PC 1: empty
  
  => Running ptr_offset::read_below_start...
  error: ptr_offset::read_below_start: found issues in <time>, errors in 1 branch (out of 1)
  bug: Out of bounds in ptr_offset::read_below_start
      --> $TESTCASE_ROOT/ptr_offset.rs:42:21
   39 |  fn read_below_start() {
      |  -------------------- 1: Entry point
      .  
   42 |      let _ = unsafe { *p };
      |                      ^^ Memory load
  PC 1: empty
  
  [1]

Test that a place must be aligned for the type of the pointer it was created
from, rather than for the type of the field being accessed.
  $ soteria-rust exec place_align.rs
  Compiling... done in <time>
  => Running place_align::access_packed_field...
  note: place_align::access_packed_field: done in <time>, ran 1 branch
  PC 1: empty
  
  => Running place_align::deref_ptr_to_packed_field...
  error: place_align::deref_ptr_to_packed_field: found issues in <time>, errors in 1 branch (out of 1)
  bug: Misaligned pointer; expected 0x0000000000000004, received 0x0000000000000001 with offset 0x0000000000000001 in place_align::deref_ptr_to_packed_field
      --> $TESTCASE_ROOT/place_align.rs:30:21
   27 |  fn deref_ptr_to_packed_field() {
      |  ----------------------------- 1: Entry point
      .  
   30 |      let _ = unsafe { *q };
      |                      ^^ Requires well-aligned pointer
  PC 1: (0x0000000000000001 <=u V|1|) /\ (V|1| <=u 0x7ffffffffffffff9)
  
  => Running place_align::access_field_of_misaligned_struct...
  error: place_align::access_field_of_misaligned_struct: found issues in <time>, errors in 1 branch (out of 1)
  bug: Misaligned pointer; expected 0x0000000000000004, received 0x0000000000000008 with offset 0x0000000000000001 in place_align::access_field_of_misaligned_struct
      --> $TESTCASE_ROOT/place_align.rs:39:21
   36 |  fn access_field_of_misaligned_struct() {
      |  ------------------------------------- 1: Entry point
      .  
   39 |      let _ = unsafe { (*p).fill };
      |                      ^^^^^^^^^ Requires well-aligned pointer
  PC 1: ((V|1| ++ 0b000) <u 0x7fffffffffffffdf) /\
        (0x0000000000000008 <=u (V|1| ++ 0b000))
  
  => Running place_align::addr_of_field_of_misaligned_struct...
  note: place_align::addr_of_field_of_misaligned_struct: done in <time>, ran 1 branch
  PC 1: empty
  
  [1]

Test unsizing a Box with a non-ZST allocator
  $ soteria-rust exec unsize_custom_alloc.rs
  Compiling... done in <time>
  => Running unsize_custom_alloc::unsize_array_with_a_non_zst_allocator...
  note: unsize_custom_alloc::unsize_array_with_a_non_zst_allocator: done in <time>, ran 1 branch
  PC 1: (0x0000000000000001 <=u V|1|) /\ (V|1| <=u 0x7ffffffffffffffb)
  
  => Running unsize_custom_alloc::upcast_with_a_pointer_allocator...
  note: unsize_custom_alloc::upcast_with_a_pointer_allocator: done in <time>, ran 1 branch
  PC 1: empty
  
Test TypeId equality and downcasting a `dyn Any`
  $ soteria-rust exec type_id.rs
  Compiling... done in <time>
  => Running type_id::main...
  note: type_id::main: done in <time>, ran 1 branch
  PC 1: distinct(V|1-2|) /\ (V|1| != V|2|) /\
        ((V|3| ++ 0b00) <u 0x7ffffffffffffffb) /\
        (0x0000000000000004 <=u (V|3| ++ 0b00)) /\ distinct(V|1|, V|2|,
       V|4|) /\ (V|1| != V|4|) /\ distinct(V|1|, V|2|, V|4|, V|5|) /\
        distinct(V|1|, V|2|, V|4|, V|5|, V|6|) /\ (V|5| != V|6|) /\
        (0b00000000000000000000000000000000000000000000000000000000000001 <=u V|3|)
  
Test that `align_offset` is answered from the allocation's alignment
  $ soteria-rust exec align_offset.rs
  Compiling... done in <time>
  => Running align_offset::offset_within_the_allocation_alignment...
  note: align_offset::offset_within_the_allocation_alignment: done in <time>, ran 1 branch
  PC 1: ((V|1| ++ 0b00) <u 0x7fffffffffffffef) /\
        (0x0000000000000004 <=u (V|1| ++ 0b00))
  
  => Running align_offset::offset_beyond_the_allocation_alignment...
  warning: std::ptr::align_offset was stubbed to avoid path explosion. This is an under-approximation, some paths may be missed.
  note: align_offset::offset_beyond_the_allocation_alignment: done in <time>, ran 1 branch
  PC 1: ((V|1| ++ 0b00) <u 0x7fffffffffffffef) /\
        (0x0000000000000004 <=u (V|1| ++ 0b00)) /\ (0b0 == extract[0-0](V|1|))
  
  => Running align_offset::offset_asked_twice_for_one_allocation...
  note: align_offset::offset_asked_twice_for_one_allocation: done in <time>, ran 1 branch
  PC 1: (0x0000000000000001 <=u V|1|) /\ (V|1| <=u 0x7fffffffffffffbe) /\
        (0b000 == extract[0-2](V|1|))
  
  => Running align_offset::offset_for_a_known_address...
  note: align_offset::offset_for_a_known_address: done in <time>, ran 1 branch
  PC 1: empty
  
  => Running align_offset::offset_wrapping_around_the_alignment...
  note: align_offset::offset_wrapping_around_the_alignment: done in <time>, ran 1 branch
  PC 1: empty
  
  => Running align_offset::offset_that_cannot_be_given...
  note: align_offset::offset_that_cannot_be_given: done in <time>, ran 1 branch
  PC 1: empty
  
  => Running align_offset::alignment_is_not_a_power_of_two...
  error: align_offset::alignment_is_not_a_power_of_two: found issues in <time>, errors in 1 branch (out of 1)
  error: Panic in align_offset::alignment_is_not_a_power_of_two
       --> $RUSTLIB/library/core/src/ptr/const_ptr.rs:1306:12
  1306 |              panic!("align_offset: align is not a power-of-two");
       |             ^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^
       |             |
       |             Triggering operation
       |             3: Call trace
       --> $TESTCASE_ROOT/align_offset.rs:82:12
    80 |  fn alignment_is_not_a_power_of_two() {
       |  ----------------------------------- 1: Entry point
    81 |      let arr = [0u8; 8];
    82 |      let _ = arr.as_ptr().align_offset(std::hint::black_box(3));
       |             -------------------------------------------------- 2: Call trace
  PC 1: empty
  
  [1]

Result::unwrap on an Err panics; core::result::unwrap_failed is generic over the error type
  $ soteria-rust exec result_unwrap.rs
  Compiling... done in <time>
  => Running result_unwrap::main...
  error: result_unwrap::main: found issues in <time>, errors in 1 branch (out of 1)
  error: Panic in result_unwrap::main
       --> $RUSTLIB/library/core/src/result.rs:1232:22
  1232 |              Err(e) => unwrap_failed("called `Result::unwrap()` on an `Err` value", e),
       |                       ^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^
       |                       |
       |                       Triggering operation
       |                       3: Call trace
       --> $TESTCASE_ROOT/result_unwrap.rs:3:4
     1 |  fn main() {
       |  -------- 1: Entry point
     2 |      let r: Result<i32, i32> = Err(1);
     3 |      r.unwrap();
       |     ---------- 2: Call trace
  PC 1: empty
  
  [1]

The global allocator must not be asked for zero bytes, by allocation or by
reallocation
  $ soteria-rust exec zero_alloc.rs
  Compiling... done in <time>
  => Running zero_alloc::alloc_zero...
  error: zero_alloc::alloc_zero: found issues in <time>, errors in 1 branch (out of 1)
  bug: Invalid allocation, wrong size or align provided in zero_alloc::alloc_zero
      --> $RUSTLIB/library/alloc/src/alloc.rs:157:8
  157 |          __rust_alloc(layout.size(), layout.alignment())
      |         ^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^
      |         |
      |         Triggering operation
      |         3: Call trace
      --> $TESTCASE_ROOT/zero_alloc.rs:7:21
    5 |  fn alloc_zero() {
      |  -------------- 1: Entry point
    6 |      let lay = Layout::from_size_align(0, 1).unwrap();
    7 |      let _ = unsafe { alloc(lay) };
      |                      ---------- 2: Call trace
  PC 1: empty
  
  => Running zero_alloc::alloc_zeroed_zero...
  error: zero_alloc::alloc_zeroed_zero: found issues in <time>, errors in 1 branch (out of 1)
  bug: Invalid allocation, wrong size or align provided in zero_alloc::alloc_zeroed_zero
      --> $RUSTLIB/library/alloc/src/alloc.rs:322:8
  322 |          __rust_alloc_zeroed(layout.size(), layout.alignment())
      |         ^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^
      |         |
      |         Triggering operation
      |         3: Call trace
      --> $TESTCASE_ROOT/zero_alloc.rs:13:21
   11 |  fn alloc_zeroed_zero() {
      |  --------------------- 1: Entry point
   12 |      let lay = Layout::from_size_align(0, 1).unwrap();
   13 |      let _ = unsafe { alloc_zeroed(lay) };
      |                      ----------------- 2: Call trace
  PC 1: empty
  
  => Running zero_alloc::realloc_zero...
  error: zero_alloc::realloc_zero: found issues in <time>, errors in 1 branch (out of 1)
  bug: Invalid allocation, wrong size or align provided in zero_alloc::realloc_zero
      --> $RUSTLIB/library/alloc/src/alloc.rs:259:13
  251 |      unsafe { realloc_nonnull(NonNull::new_unchecked(ptr), layout, new_size) }
      |              -------------------------------------------------------------- 3: Call trace
      .  
  259 |      unsafe { __rust_realloc(ptr, layout.size(), layout.alignment(), new_size) }
      |              ^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^
      |              |
      |              Triggering operation
      |              4: Call trace
      --> $TESTCASE_ROOT/zero_alloc.rs:23:20
   18 |  fn realloc_zero() {
      |  ---------------- 1: Entry point
      .  
   23 |              let q = realloc(p, lay, 0);
      |                     ------------------ 2: Call trace
  PC 1: (0x0000000000000001 <=u V|1|) /\ (V|1| <=u 0x7ffffffffffffffa)
  
  => Running zero_alloc::alloc_one...
  note: zero_alloc::alloc_one: done in <time>, ran 1 branch
  PC 1: (0x0000000000000001 <=u V|1|) /\ (V|1| <=u 0x7ffffffffffffffd)
  
  [1]

Test that a slice of zero-sized values longer than isize::MAX can be indexed
  $ soteria-rust exec zst_index.rs
  Compiling... done in <time>
  => Running zst_index::main...
  note: zst_index::main: done in <time>, ran 1 branch
  PC 1: empty
  
