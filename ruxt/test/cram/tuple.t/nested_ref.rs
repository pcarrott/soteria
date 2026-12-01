// A reference to a tuple that holds a reference: the outer place borrows from
// the inner one, so it is dropped first.
pub struct Flag {
    set: bool,
}
pub fn flag() -> Flag {
    Flag { set: false }
}
pub fn set(t: &mut (&mut Flag, u8)) {
    t.0.set = true
}
pub fn check(f: Flag) {
    if f.set {
        unsafe { std::hint::unreachable_unchecked() }
    }
}
