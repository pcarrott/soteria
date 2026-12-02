// Like self_manually_drop.rs, through a shared reference.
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
pub fn set<'a>(x: &'a D<'a>, f: &mut Flag) {
    let _ = x.r;
    f.set = true;
}
pub fn check(f: &mut Flag) {
    if f.set {
        unsafe { std::hint::unreachable_unchecked() }
    }
}
