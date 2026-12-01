// The value behind the last argument does not borrow from the others, so we
// still learn from it.
pub struct Flag {
    set: bool,
}
pub fn flag() -> Flag {
    Flag { set: false }
}
pub fn none() -> Option<&'static u32> {
    None
}
pub fn link<'a>(x: &mut Option<&'a u32>, y: &'a u32, f: &mut Flag) {
    *x = Some(y);
    f.set = true
}
pub fn check(f: Flag) {
    if f.set {
        unsafe { std::hint::unreachable_unchecked() }
    }
}
