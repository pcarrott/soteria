// Safe: copies the byte of a T through a MaybeUninit<u8>, which may be
// uninitialised.
use std::mem::{self, MaybeUninit};

pub fn through_maybe_uninit<T>(x: T) -> T {
    if mem::size_of::<T>() == 1 {
        unsafe {
            let byte: MaybeUninit<u8> = mem::transmute_copy(&x);
            mem::forget(x);
            mem::transmute_copy(&byte)
        }
    } else {
        x
    }
}
