// Unsound: libc's malloc returns NULL for a size that no allocation may have,
// which this library writes to.
unsafe extern "C" {
    fn malloc(size: usize) -> *mut u8;
    fn free(p: *mut u8);
}
pub struct Buf {
    p: *mut u8,
}
pub fn new(n: usize) -> Buf {
    let p = unsafe { malloc(n) };
    if n > 0 {
        unsafe { *p = 0 };
    }
    Buf { p }
}
impl Drop for Buf {
    fn drop(&mut self) {
        unsafe { free(self.p) }
    }
}
