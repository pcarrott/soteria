// Unsound: `bad` reads past the array, which `new` leaves uninitialised; it is
// only reached by a type variable that accepts any bytes.
#![allow(deprecated, invalid_value)]
use std::mem::{self, ManuallyDrop};
pub struct W<T> {
    x: ManuallyDrop<[T; 2]>,
    n: usize,
}
impl<T> W<T> {
    pub fn new() -> Self {
        W {
            x: unsafe { mem::uninitialized() },
            n: 0,
        }
    }
    pub fn bad(&self) -> u8 {
        if mem::size_of::<T>() != 0 {
            unsafe { *(self.x.as_ptr().add(3 + self.n) as *const u8) }
        } else {
            0
        }
    }
}
