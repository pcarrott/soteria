// The value behind the argument may borrow from itself, and its drop uses its
// lifetime: no safe client can drop it, so the call is not analysed, rather
// than reporting what it owns as leaked.
pub struct D<'a> {
    r: Option<&'a u32>,
    b: Box<u32>,
}
impl Drop for D<'_> {
    fn drop(&mut self) {}
}
pub fn new<'a>() -> D<'a> {
    D {
        r: None,
        b: Box::new(0),
    }
}
pub fn set<'a>(x: &'a mut D<'a>) {
    x.r = None
}
