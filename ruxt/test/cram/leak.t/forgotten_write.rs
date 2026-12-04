// The value replaced behind a returned mutable reference cannot be dropped, so
// the witness forgets it.
use std::cell::Cell;
pub struct S {
    c: Cell<*mut i32>,
    flag: bool,
    p: *mut u32,
}
pub fn new() -> S {
    S {
        c: Cell::new(std::ptr::null_mut()),
        flag: false,
        p: std::ptr::null_mut(),
    }
}
pub fn null() -> Cell<*mut i32> {
    Cell::new(std::ptr::null_mut())
}
pub fn f(s: &mut S) -> &mut Cell<*mut i32> {
    s.flag = true;
    &mut s.c
}
pub fn set(x: &mut S) {
    if x.flag {
        unsafe { *x.p = 0 }
    }
}
