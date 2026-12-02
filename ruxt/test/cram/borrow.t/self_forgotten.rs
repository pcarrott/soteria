// The output borrows from the value behind the argument, which borrows from
// itself, and its drop cannot be run: it is forgotten within the block, before
// the value is dropped.
use std::cell::Cell;
pub struct S<'a> {
    r: Option<&'a u32>,
    b: Box<u32>,
}
pub struct K<'a> {
    c: Cell<*mut u32>,
    r: &'a u32,
}
pub struct Flag {
    set: bool,
}
pub fn new<'a>() -> S<'a> {
    S {
        r: None,
        b: Box::new(0),
    }
}
pub fn flag() -> Flag {
    Flag { set: false }
}
pub fn get<'a>(x: &'a mut S<'a>, f: &mut Flag) -> K<'a> {
    f.set = true;
    K {
        c: Cell::new(std::ptr::null_mut()),
        r: &*x.b,
    }
}
pub fn check(f: &mut Flag) {
    if f.set {
        unsafe { std::hint::unreachable_unchecked() }
    }
}
