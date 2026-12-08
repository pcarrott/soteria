// Unsound: writes past the end of the reallocated block.
unsafe extern "C" {
    fn malloc(size: usize) -> *mut u8;
    fn realloc(p: *mut u8, size: usize) -> *mut u8;
}
pub fn bad() {
    unsafe {
        let p = malloc(1);
        if p.is_null() { return }
        let q = realloc(p, 2);
        if q.is_null() { return }
        *q.add(2) = 0
    }
}
