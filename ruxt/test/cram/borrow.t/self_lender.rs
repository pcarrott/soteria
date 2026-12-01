// The value behind the first argument may borrow from itself and from the
// second argument: it is not used after the call, so we learn from the second.
pub struct Flag {
    set: bool,
}
pub fn flag() -> Flag {
    Flag { set: false }
}
pub fn none() -> Option<&'static Flag> {
    None
}
pub fn link<'a>(x: &'a mut Option<&'a Flag>, y: &'a mut Flag) {
    y.set = true;
    *x = None
}
pub fn check(f: Flag) {
    if f.set {
        unsafe { std::hint::unreachable_unchecked() }
    }
}
