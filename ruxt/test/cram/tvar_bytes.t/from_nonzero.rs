// Unsound, but not found: makes a T out of a non-zero byte, which may not be a
// T for any instantiation, so the path is given up rather than crash.
use std::mem;
pub fn from_nonzero<T>() -> Option<T> {
    if mem::size_of::<T>() == 1 {
        let b = 5u8;
        Some(unsafe { mem::transmute_copy::<u8, T>(&b) })
    } else {
        None
    }
}
