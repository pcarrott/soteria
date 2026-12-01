// The returned references borrow from the argument, which is dropped after the
// call: no summary is inferred from them.
pub struct S {
    a: u32,
}
pub fn new(a: u32) -> S {
    S { a }
}
pub fn get_opt(s: &S) -> Option<&u32> {
    Some(&s.a)
}
pub fn get_tuple(s: &S) -> (&u32, u8) {
    (&s.a, 0)
}
pub fn read_opt(o: Option<&u32>) -> u32 {
    match o {
        Some(r) => *r,
        None => 0,
    }
}
pub fn read_tuple(t: (&u32, u8)) -> u32 {
    *t.0
}
