A static has a single address, but each execution allocates its own copy: a
summary that holds a static is given up, so that it does not differ from the
static. The arena's empty footer is the static it was made from
  $ ruxt arena.rs --stats stats.json
  Compiling... done in <time>
  No type unsoundness found!
  $ grep -c "Static in a summary" stats.json
  1
Freeing the static is missed: the arena's summaries are given up
  $ ruxt arena_free.rs --stats stats.json
  Compiling... done in <time>
  No type unsoundness found!
  $ grep -c "Static in a summary" stats.json
  1
The initial value of a static of a dependency holds a null pointer constant,
which is a pointer without provenance
  $ ruxt dependency/user
  Compiling... done in <time>
  warning: An atomic intrinsic was encountered; it will be executed as sequential code
  Null dereference at src/lib.rs:4:13-29, witnessed by:
  #[test]
  fn witness() {
      crate::bad();
  }
  [1]
