// The tuple behind the argument may borrow from itself: no component of it can
// be moved out after the call, so we learn nothing from the flag.
pub struct Flag {
    set: bool,
}
pub fn flag() -> Flag {
    Flag { set: false }
}
pub fn none() -> &'static u32 {
    &0
}
pub fn f<'a>(x: &'a mut (&'a u32, Flag)) {
    x.1.set = true
}
pub fn check(f: Flag) {
    if f.set {
        unsafe { std::hint::unreachable_unchecked() }
    }
}
