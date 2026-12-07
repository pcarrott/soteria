// Unsound: the witness instantiates `T` explicitly, as it occurs in no value.
pub struct S<T> {
    p: *mut T,
    n: usize,
}
pub fn new<T>(n: usize) -> S<T> {
    S { p: std::ptr::null_mut(), n }
}
pub fn write<T>(s: &S<T>) {
    if s.n == 3 {
        unsafe { *(s.p as *mut u8) = 0 }
    }
}
