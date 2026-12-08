// Unsound: reads the byte of a T as a u8, but it may be uninitialised.
use std::mem;

pub fn as_byte<T>(x: T) -> u8 {
    if mem::size_of::<T>() == 1 {
        unsafe { mem::transmute_copy(&x) }
    } else {
        0
    }
}
