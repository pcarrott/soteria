pub unsafe trait Array {
    fn size() -> usize;
}
pub fn size<A: Array>() -> usize {
    A::size()
}
