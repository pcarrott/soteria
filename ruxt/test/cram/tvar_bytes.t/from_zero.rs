// Unsound: makes a T out of a zero byte, which is a T for some instantiations,
// but not one that was ever made: dropping it drops one T too many.
use std::mem;
pub fn from_zero<T>() -> Option<T> {
    if mem::size_of::<T>() == 1 {
        let b = 0u8;
        Some(unsafe { mem::transmute_copy::<u8, T>(&b) })
    } else {
        None
    }
}
