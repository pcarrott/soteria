Memory leaks are reported separately from type unsoundness
  $ ruxt leak.rs
  Compiling... done in <time>
  No type unsoundness found!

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
  No type unsoundness found!
  $ ruxt non_null.rs
  Compiling... done in <time>
  No type unsoundness found!
  $ ruxt manually_drop.rs
  Compiling... done in <time>
  No type unsoundness found!
  $ ruxt noop_drop.rs
  Compiling... done in <time>
  No type unsoundness found!

Dropping from the structure still finds errors
  $ ruxt aliased_boxes.rs
  Compiling... done in <time>
  No type unsoundness found!

A leak is still found next to a type of another crate
  $ ruxt foreign_leak.rs
  Compiling... done in <time>
  No type unsoundness found!

The contents of a box are dropped before the box is freed
  $ ruxt box_contents.rs
  Compiling... done in <time>
  No type unsoundness found!

Values whose drop cannot be run are forgotten
  $ ruxt forgotten.rs
  Compiling... done in <time>
  No type unsoundness found!

Values replaced behind returned mutable references are forgotten when their
drop cannot be run
  $ ruxt forgotten_write.rs
  Compiling... done in <time>
  ruxt: internal error, uncaught exception:
        Failure("Unexpected bound variable")
        
  [125]

Forgotten values do not keep the places they borrow borrowed
  $ ruxt forgotten_borrow.rs
  Compiling... done in <time>
  ruxt: internal error, uncaught exception:
        Failure("Unexpected bound variable")
        
  [125]

Reads through returned references are safe code: a copy for Copy values, and a
retag otherwise
  $ ruxt read_copy.rs
  Compiling... done in <time>
  No type unsoundness found!
  $ ruxt read_ref.rs
  Compiling... done in <time>
  No type unsoundness found!

Writes through returned mutable references replace the old value
  $ ruxt write.rs
  Compiling... done in <time>
  No type unsoundness found!
