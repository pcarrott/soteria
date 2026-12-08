// Safe: reads the bytes around a T, but none of its own.
use std::mem;

#[repr(C)]
pub struct P<T>(pub u8, pub T, pub u8);

pub fn new_p<T>(x: T) -> P<T> {
    P(1, x, 2)
}

pub fn neighbours<T>(p: &P<T>) -> u8 {
    if mem::size_of::<T>() == 0 {
        return 0;
    }
    let base = p as *const P<T> as *const u8;
    unsafe { *base + *base.add(1 + mem::size_of::<T>()) }
}
