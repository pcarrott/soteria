Basic code, reference gets invalidated
  $ soteria-rust exec raw-ptrs.rs
  Compiling... done in <time>
  => Running raw_ptrs::main...
  note: raw_ptrs::main: done in <time>, ran 1 branch
  PC 1: empty
  

Simple tree borrow violation
  $ soteria-rust exec simple-fail.rs
  Compiling... done in <time>
  => Running simple_fail::main...
  error: simple_fail::main: found issues in <time>, errors in 1 branch (out of 1)
  bug: Aliasing error in simple_fail::main
      --> $TESTCASE_ROOT/simple-fail.rs:8:4
    3 |  fn main() {
      |  -------- 1: Entry point
      .  
    8 |      *y = 20; // UB: y is disabled
      |     ^^^^^^^ Memory store
  PC 1: empty
  
  [1]

Raw pointers don't get new tags
  $ soteria-rust exec raw-ptrs.rs
  Compiling... done in <time>
  => Running raw_ptrs::main...
  note: raw_ptrs::main: done in <time>, ran 1 branch
  PC 1: empty
  

Raw pointers can access outside the parent's range, with offsets
  $ soteria-rust exec offsets.rs
  Compiling... done in <time>
  => Running offsets::main...
  warning: offsets::main (<time>): an unsupported feature was reached
  Offset place projection
  
  If you think Soteria should handle this, please consider opening an issue at https://github.com/soteria-tools/soteria/issues
  
  [2]

Can have two mutable protected refs to the same allocation, if they don't overlap
  $ soteria-rust exec two-mut-protected.rs
  Compiling... done in <time>
  => Running two_mut_protected::main...
  note: two_mut_protected::main: done in <time>, ran 1 branch
  PC 1: empty
  

UnsafeCell allow foreign writes followed by local writes
  $ soteria-rust exec cell.rs
  Compiling... done in <time>
  => Running cell::main...
  note: cell::main: done in <time>, ran 1 branch
  PC 1: empty
  

Deallocating memory that is strongly protected by an interior mutable reference is allowed
  $ soteria-rust exec cell-dealloc.rs
  Compiling... done in <time>
  => Running cell_dealloc::main...
  warning: cell_dealloc::main (<time>): an unsupported feature was reached
  Extern function _RNvCs74CWIGWmUW0_7___rustc35___rust_no_alloc_shim_is_unstable_v2 is not handled
  
  If you think Soteria should handle this, please consider opening an issue at https://github.com/soteria-tools/soteria/issues
  
  [2]

Deallocating memory that is strongly protected by a mutable reference is not
  $ soteria-rust exec protected-dealloc.rs
  Compiling... done in <time>
  => Running protected_dealloc::main...
  warning: protected_dealloc::main (<time>): an unsupported feature was reached
  Extern function _RNvCs74CWIGWmUW0_7___rustc35___rust_no_alloc_shim_is_unstable_v2 is not handled
  
  If you think Soteria should handle this, please consider opening an issue at https://github.com/soteria-tools/soteria/issues
  
  [2]

Nested UnsafeCells work too -- skipped for now, due to Charon changing the translation of IS_ZST
  $ soteria-rust exec nested.rs
  Compiling... done in <time>
  => Running nested::main...
  note: nested::main: done in <time>, ran 1 branch
  PC 1: empty
  

Test --ignore-aliasing flag
  $ soteria-rust exec simple-fail.rs --ignore-aliasing
  Compiling... done in <time>
  => Running simple_fail::main...
  note: simple_fail::main: done in <time>, ran 1 branch
  PC 1: empty
  
