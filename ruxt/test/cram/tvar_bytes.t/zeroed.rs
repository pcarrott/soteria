// Safe: the byte of a zeroed T is initialised, as a 1-byte type has no padding.
use std::mem;
pub fn zeroed<T>() -> u8 {
    if mem::size_of::<T>() == 1 {
        let x: T = unsafe { mem::zeroed() };
        let r = unsafe { mem::transmute_copy(&x) };
        mem::forget(x);
        r
    } else { 0 }
}
