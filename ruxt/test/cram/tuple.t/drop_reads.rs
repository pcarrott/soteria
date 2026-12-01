// The component that is not learned reads the argument when it is dropped.
pub struct Flag {
    set: bool,
}
pub struct S {
    a: u32,
}
pub struct W<'a> {
    r: &'a u32,
}
impl Drop for W<'_> {
    fn drop(&mut self) {
        let _ = *self.r;
    }
}
pub fn new() -> S {
    S { a: 0 }
}
pub fn get(s: &S) -> (W<'_>, Flag) {
    (W { r: &s.a }, Flag { set: false })
}
pub fn check(f: Flag) {
    if f.set {
        unsafe { std::hint::unreachable_unchecked() }
    }
}
