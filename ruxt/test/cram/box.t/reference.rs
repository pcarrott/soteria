// A box may hold a reference, which points to a place that we learn from.
pub struct Flag {
    set: bool,
}
pub fn flag() -> Flag {
    Flag { set: false }
}
pub fn set(b: Box<&mut Flag>) {
    b.set = true
}
pub fn check(f: Flag) {
    if f.set {
        unsafe { std::hint::unreachable_unchecked() }
    }
}
