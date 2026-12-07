// Unsound when `T` is of size 4: the witness instantiates `T` with a type of
// that size, although it occurs in no value.
pub struct S<T> {
    p: *mut T,
}
pub fn new<T>() -> S<T> {
    S { p: core::ptr::null_mut() }
}
pub fn write<T>(s: &S<T>) {
    if core::mem::size_of::<T>() == 4 {
        unsafe { *(s.p as *mut u8) = 0 }
    }
}
