// Safe: writes within the reallocated block, and frees it.
unsafe extern "C" {
    fn malloc(size: usize) -> *mut u8;
    fn realloc(p: *mut u8, size: usize) -> *mut u8;
    fn free(p: *mut u8);
}
pub fn ok() -> u8 {
    unsafe {
        let p = malloc(1);
        if p.is_null() { return 0 }
        *p = 7;
        let q = realloc(p, 2);
        if q.is_null() { free(p); return 0 }
        *q.add(1) = 0;
        let x = *q;
        free(q);
        x
    }
}
