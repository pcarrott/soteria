// Unsound: reads the byte of a T kept in a ManuallyDrop as a u8, but it may be
// uninitialised.
use std::mem::{self, ManuallyDrop};

pub fn wrapped<T>(x: T) -> u8 {
    if mem::size_of::<T>() == 1 {
        let x = ManuallyDrop::new(x);
        unsafe { mem::transmute_copy::<T, u8>(&*x) }
    } else {
        0
    }
}
