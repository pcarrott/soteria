// Leaks its argument when `T` is of size 12. The witness instantiates `T` with
// a type that owns memory, padded to that size.
pub fn leak<T>(x: T) {
    if core::mem::size_of::<T>() == 12 {
        core::mem::forget(x)
    }
}
