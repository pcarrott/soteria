// The components of a tuple behind a mutable reference are learned
// separately, from nested tuples and tuples of one element.
pub struct Flag {
    set: bool,
}
pub fn flag() -> Flag {
    Flag { set: false }
}
pub fn set(t: &mut (u8, ((Flag,), u16))) {
    (t.1).0 .0.set = true
}
pub fn check(f: Flag) {
    if f.set {
        unsafe { std::hint::unreachable_unchecked() }
    }
}
