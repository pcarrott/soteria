// Unsound: reallocates to a size of 0, which is UB.
unsafe extern "C" {
    fn malloc(size: usize) -> *mut u8;
    fn realloc(p: *mut u8, size: usize) -> *mut u8;
    fn free(p: *mut u8);
}
pub fn resize(n: usize) {
    unsafe {
        let p = malloc(1);
        if p.is_null() { return }
        let q = realloc(p, n);
        if q.is_null() { free(p) } else { free(q) }
    }
}
