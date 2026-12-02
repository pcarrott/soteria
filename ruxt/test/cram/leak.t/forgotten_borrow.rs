// A forgotten value that borrows a place does not keep it borrowed: the witness
// forgets it rather than keeping it until its end.
use std::cell::Cell;
pub struct S<'a> {
    f: Option<Box<dyn Fn() + 'a>>,
    c: &'a Cell<u32>,
}
pub fn zero() -> Cell<u32> {
    Cell::new(0)
}
pub fn new<'a>(c: &'a Cell<u32>) -> S<'a> {
    c.set(1);
    S { f: None, c }
}
pub fn check(c: &mut Cell<u32>) {
    if c.get() == 1 {
        unsafe { std::hint::unreachable_unchecked() }
    }
}
