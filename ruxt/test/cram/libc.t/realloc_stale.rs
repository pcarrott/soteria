// Unsound: uses the pointer that realloc freed.
unsafe extern "C" {
    fn malloc(size: usize) -> *mut u8;
    fn realloc(p: *mut u8, size: usize) -> *mut u8;
    fn free(p: *mut u8);
}
pub fn stale() {
    unsafe {
        let p = malloc(1);
        if p.is_null() { return }
        let q = realloc(p, 2);
        if q.is_null() { free(p); return }
        *p = 0;
        free(q);
    }
}
