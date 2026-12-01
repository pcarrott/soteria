// A box argument is built from a summary of its contents.
pub struct Flag {
    set: bool,
}
pub fn flag() -> Flag {
    Flag { set: false }
}
pub fn set(f: &mut Flag) {
    f.set = true
}
pub fn check(b: Box<Flag>) {
    if b.set {
        unsafe { std::hint::unreachable_unchecked() }
    }
}
