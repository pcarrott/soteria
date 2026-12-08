// Unsound: reads the second byte of a 2-byte T kept in a ManuallyDrop as a u8,
// but it may be uninitialised.
use std::mem::{self, ManuallyDrop};

pub fn partial_wrapped<T>(x: T) -> u8 {
    if mem::size_of::<T>() == 2 {
        let x = ManuallyDrop::new(x);
        unsafe { *(&*x as *const T as *const u8).add(1) }
    } else {
        0
    }
}
