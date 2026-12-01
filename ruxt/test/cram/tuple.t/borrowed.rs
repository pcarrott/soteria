// The components that cannot borrow from the arguments are still learned.
pub struct Flag {
    set: bool,
}
pub struct S {
    a: u32,
}
pub fn new() -> S {
    S { a: 0 }
}
pub fn get(s: &S) -> (&u32, Flag) {
    (&s.a, Flag { set: true })
}
pub fn check(f: Flag) {
    if f.set {
        unsafe { std::hint::unreachable_unchecked() }
    }
}
