// Unsound when `T` is of size 12: its argument is dropped twice. The second
// drop finds the value missing, and the witness keeps the size of `T` that the
// path needs.
pub fn double_drop<T>(x: T) {
    if core::mem::size_of::<T>() == 12 {
        let y = unsafe { core::ptr::read(&x) };
        drop(y);
    }
}
