// Unsound: malloc(0) returns a pointer to no memory, which this library writes
// to.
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
    unsafe { *p = 0 };
    Buf { p }
}
impl Drop for Buf {
    fn drop(&mut self) {
        unsafe { free(self.p) }
    }
}
