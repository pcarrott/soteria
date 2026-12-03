  $ soteria-rust exec array_init.rs
  Compiling... done in <time>
  => Running array_init::main...
  note: array_init::main: done in <time>, ran 1 branch
  PC 1: empty
  

  $ soteria-rust exec reborrow_chain.rs
  Compiling... done in <time>
  => Running reborrow_chain::main...
  note: reborrow_chain::main: done in <time>, ran 1 branch
  PC 1: empty
  

  $ soteria-rust exec reborrow_tree.rs
  Compiling... done in <time>
  => Running reborrow_tree::main...
  note: reborrow_tree::main: done in <time>, ran 1 branch
  PC 1: empty
  

  $ soteria-rust exec btreeset_sort.rs
  Compiling... done in <time>
  => Running btreeset_sort::test_treeset_is_ordered...
  warning: btreeset_sort::test_treeset_is_ordered (<time>): an unsupported feature was reached
  Extern function _RNvCs74CWIGWmUW0_7___rustc35___rust_no_alloc_shim_is_unstable_v2 is not handled
  
  If you think Soteria should handle this, please consider opening an issue at https://github.com/soteria-tools/soteria/issues
  
  [2]

  $ soteria-rust exec writealot.rs
  Compiling... done in <time>
  => Running writealot::main...
  note: writealot::main: done in <time>, ran 1 branch
  PC 1: empty
  
  $ soteria-rust exec writealotloop.rs
  Compiling... done in <time>
  => Running writealotloop::main...
  note: writealotloop::main: done in <time>, ran 1 branch
  PC 1: empty
  
