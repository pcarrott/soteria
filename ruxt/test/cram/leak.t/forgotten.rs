// A value whose drop cannot be run is forgotten, by the analysis and by the
// witness.
pub struct S {
    v: Vec<i32>,
}
pub fn new() -> S {
    S { v: Vec::new() }
}
pub fn leak(s: &S) -> usize {
    Box::leak(Box::new(1));
    s.v.len()
}
