// Unsound: writes through a null pointer after zeroing a type variable that is
// not zero-sized.
pub fn after_zeroed<T>() {
    assert!(std::mem::size_of::<T>() > 0);
    let _x: std::mem::ManuallyDrop<T> = unsafe { std::mem::zeroed() };
    unsafe { *std::ptr::null_mut::<u8>() = 0 }
}
