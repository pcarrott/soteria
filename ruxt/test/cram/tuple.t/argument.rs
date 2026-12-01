// A tuple argument is built from the summaries of its components.
pub struct Flag {
    set: bool,
}
pub fn flag() -> Flag {
    Flag { set: false }
}
pub fn set(f: &mut Flag) {
    f.set = true
}
pub fn check(t: (Flag, u8)) {
    if t.0.set {
        unsafe { std::hint::unreachable_unchecked() }
    }
}
