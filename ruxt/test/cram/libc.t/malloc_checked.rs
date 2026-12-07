// Sound: libc's malloc returns NULL for a size that no allocation may have,
// which this library checks for, and a pointer to free for a size of 0.
unsafe extern "C" {
    fn malloc(size: usize) -> *mut u8;
    fn free(p: *mut u8);
}
pub struct Buf {
    p: *mut u8,
}
pub fn new(n: usize) -> Buf {
    let p = unsafe { malloc(n) };
    if p.is_null() {
        panic!("out of memory")
    }
    Buf { p }
}
impl Drop for Buf {
    fn drop(&mut self) {
        unsafe { free(self.p) }
    }
}
