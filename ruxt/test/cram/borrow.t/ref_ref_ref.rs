// References to references to references are produced like any reference.
pub struct Flag {
    set: bool,
}
pub fn flag() -> Flag {
    Flag { set: true }
}
pub fn check(x: &&&Flag) {
    if x.set {
        unsafe { std::hint::unreachable_unchecked() }
    }
}
