// A forgotten value that borrows a place does not keep it borrowed: the witness
// forgets it rather than keeping it until its end.
use std::cell::Cell;
use std::num::Wrapping;
pub fn zero() -> Cell<u32> {
    Cell::new(0)
}
pub fn new<'a>(c: &'a Cell<u32>) -> Wrapping<(*mut i32, &'a Cell<u32>)> {
    c.set(1);
    Wrapping((std::ptr::null_mut(), c))
}
pub fn check(c: &mut Cell<u32>) {
    if c.get() == 1 {
        unsafe { std::hint::unreachable_unchecked() }
    }
}
