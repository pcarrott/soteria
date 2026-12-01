// The contents of a returned box are learned by moving them out of it.
pub struct Flag {
    set: bool,
}
pub fn boxed() -> Box<Flag> {
    Box::new(Flag { set: true })
}
pub fn check(f: Flag) {
    if f.set {
        unsafe { std::hint::unreachable_unchecked() }
    }
}
