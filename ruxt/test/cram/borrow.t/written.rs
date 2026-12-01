// The output is a mutable reference to a reference: the place that the written
// reference points to outlives the lender, whose drop relies on the value
// behind it.
pub struct S<'b> {
    r: &'b u32,
}
impl Drop for S<'_> {
    fn drop(&mut self) {
        if *self.r != 0 {
            unsafe { std::hint::unreachable_unchecked() }
        }
    }
}
pub fn new() -> S<'static> {
    S { r: &0 }
}
pub fn r_mut<'a, 'b>(s: &'a mut S<'b>) -> &'a mut &'b u32 {
    &mut s.r
}
