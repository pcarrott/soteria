// A tuple argument may hold references, which point to places that we learn
// from after the call.
pub struct Flag {
    set: bool,
}
pub fn flag() -> Flag {
    Flag { set: false }
}
pub fn set(t: (&mut Flag, u8)) {
    t.0.set = true
}
pub fn check(f: Flag) {
    if f.set {
        unsafe { std::hint::unreachable_unchecked() }
    }
}
