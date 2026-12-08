// Leaks: a failed realloc keeps the block, which this library forgets.
unsafe extern "C" {
    fn malloc(size: usize) -> *mut u8;
    fn realloc(p: *mut u8, size: usize) -> *mut u8;
    fn free(p: *mut u8);
}
pub fn grow(n: usize) {
    unsafe {
        let p = malloc(1);
        if p.is_null() { return }
        if n == 0 { free(p); return }
        let q = realloc(p, n);
        if !q.is_null() { free(q) }
    }
}
