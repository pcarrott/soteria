// Unsound: the first byte of a zeroed 2-byte T is 0, so it writes through null.
use std::mem;
pub fn zeroed_partial<T>() -> u8 {
    if mem::size_of::<T>() == 2 {
        let x: T = unsafe { mem::zeroed() };
        let r = unsafe { mem::transmute_copy(&x) };
        mem::forget(x);
        if r == 0u8 { unsafe { *(core::ptr::null_mut::<u8>()) = 0 } }
        r
    } else { 0 }
}
