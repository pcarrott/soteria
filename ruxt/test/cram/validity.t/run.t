Test RUXt checks the validity of returned values
  $ ruxt dangle.rs
  Compiling... done in <time>
  Use after free in dangle::dangle, witnessed by:
  #[test]
  fn witness() {
      crate::dangle();
  }
  [1]
