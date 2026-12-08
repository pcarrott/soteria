// Unsound: reads the first byte of a 2-byte T as a u8, but it may be
// uninitialised.
use std::mem;

pub fn partial<T>(x: T) -> u8 {
    if mem::size_of::<T>() == 2 {
        unsafe { mem::transmute_copy(&x) }
    } else {
        0
    }
}
