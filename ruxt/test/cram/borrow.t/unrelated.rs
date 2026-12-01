// The lifetime of the returned value is not that of the argument's reference,
// so the returned value cannot borrow from it.
#[derive(Clone, Copy)]
pub struct Holder<'a> {
    r: Option<&'a u32>,
    bad: bool,
}
pub fn new() -> Holder<'static> {
    Holder { r: None, bad: false }
}
pub fn rewrap<'a, 'b>(x: &'a Holder<'b>) -> Holder<'b> {
    Holder { r: x.r, bad: true }
}
pub fn check(h: Holder<'_>) {
    if h.bad {
        unsafe { std::hint::unreachable_unchecked() }
    }
}
