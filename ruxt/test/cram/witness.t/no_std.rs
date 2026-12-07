// Unsound: the witness of a `no_std` crate cannot name `std`.
#![no_std]
pub struct S {
    p: *mut u8,
}
pub fn new() -> S {
    S { p: core::ptr::null_mut() }
}
impl Drop for S {
    fn drop(&mut self) {
        unsafe { *self.p = 0 }
    }
}
