pub unsafe trait Array {
    fn size() -> usize;
}
unsafe impl<T> Array for [T; 1] {
    fn size() -> usize {
        1
    }
}
pub struct Len(usize);
impl Len {
    pub fn new(n: usize) -> Len {
        Len(n)
    }
}
pub struct V<A: Array>(A);
impl<A: Array> V<A> {
    // Only input of the instance's types: a summary of a function without
    // instances
    pub fn peek(l: Len) -> u8 {
        let buf = [0u8; 4];
        unsafe { *buf.as_ptr().add(l.0 + A::size()) }
    }
}
