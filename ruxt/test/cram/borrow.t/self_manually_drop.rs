// The value behind the argument may borrow from itself, and its drop uses its
// lifetime: it is wrapped in ManuallyDrop in the block around the call, after
// which the flag set by the call is checked.
pub struct D<'a> {
    r: Option<&'a u32>,
    b: Box<u32>,
}
impl Drop for D<'_> {
    fn drop(&mut self) {}
}
pub struct Flag {
    set: bool,
}
pub fn new<'a>() -> D<'a> {
    D {
        r: None,
        b: Box::new(0),
    }
}
pub fn flag() -> Flag {
    Flag { set: false }
}
pub fn set<'a>(x: &'a mut D<'a>, f: &mut Flag) {
    x.r = None;
    f.set = true;
}
pub fn check(f: &mut Flag) {
    if f.set {
        unsafe { std::hint::unreachable_unchecked() }
    }
}
