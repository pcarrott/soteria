// The unit type is the empty tuple: it is built without summaries.
pub struct Flag {
    set: bool,
}
pub fn from_unit(_u: ()) -> Flag {
    Flag { set: true }
}
pub fn check(f: Flag) {
    if f.set {
        unsafe { std::hint::unreachable_unchecked() }
    }
}
