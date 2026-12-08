// Unsound: the byte of a zeroed T kept in a ManuallyDrop is 0, so it writes
// through null.
use std::mem::{self, ManuallyDrop};

pub fn wrapped_zeroed<T>() {
    if mem::size_of::<T>() == 1 {
        let x = ManuallyDrop::new(unsafe { mem::zeroed::<T>() });
        if unsafe { mem::transmute_copy::<T, u8>(&*x) } == 0 {
            unsafe { *core::ptr::null_mut::<u8>() = 0 }
        }
    }
}
