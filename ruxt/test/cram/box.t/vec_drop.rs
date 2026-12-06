// The Drop impl of Vec has clauses that its type does not list in the same way:
// it is run with the proofs of the same predicates. The Vec owns a box of the
// block that the Drop impl of S also frees: it is freed twice.
pub struct S {
    v: Vec<Box<u32>>,
    p: *mut u32,
}
impl Drop for S {
    fn drop(&mut self) {
        unsafe { drop(Box::from_raw(self.p)) }
    }
}
pub fn new() -> S {
    S {
        v: Vec::new(),
        p: Box::into_raw(Box::new(0)),
    }
}
pub fn alias(s: &mut S) {
    s.v.push(unsafe { Box::from_raw(s.p) });
}
pub fn clear(s: &mut S) {
    s.v = Vec::new();
}
