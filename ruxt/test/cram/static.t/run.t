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
