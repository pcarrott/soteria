// Unsound: both functions write through a null pointer, but `bad_clone` is
// skipped for its `Clone` bound and `bad_array` for its const generic.
pub fn bad_clone<T: Clone>(_x: T) {
    unsafe { *std::ptr::null_mut::<u8>() = 0 }
}

pub fn bad_array<const N: usize>(_x: [u8; N]) {
    unsafe { *std::ptr::null_mut::<u8>() = 0 }
}
