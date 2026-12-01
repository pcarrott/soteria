// The returned tuple may borrow from a reference within a tuple argument: only
// its other component is learned.
pub struct Flag {
    set: bool,
}
pub struct S {
    a: u32,
}
pub fn new() -> S {
    S { a: 0 }
}
pub fn get<'a>(t: (&'a S, u8)) -> (&'a u32, Flag) {
    (&t.0.a, Flag { set: true })
}
pub fn check(f: Flag) {
    if f.set {
        unsafe { std::hint::unreachable_unchecked() }
    }
}
