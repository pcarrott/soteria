// The components of a returned tuple are learned separately.
pub struct Flag {
    set: bool,
}
pub fn pair() -> (u32, Flag) {
    (0, Flag { set: true })
}
pub fn check(f: Flag) {
    if f.set {
        unsafe { std::hint::unreachable_unchecked() }
    }
}
