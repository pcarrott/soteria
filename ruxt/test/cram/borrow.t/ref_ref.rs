// References to references point to places holding references, which are
// dropped before the places they borrow from.
pub struct Flag {
    set: bool,
}
pub fn flag() -> Flag {
    Flag { set: false }
}
pub fn set(x: &mut &mut Flag) {
    x.set = true
}
pub fn check(f: Flag) {
    if f.set {
        unsafe { std::hint::unreachable_unchecked() }
    }
}
