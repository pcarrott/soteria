// Unsound: an uninitialised type variable is invalid if it is at least as large
// as a pointer, the size of the witness's types with a validity invariant;
// otherwise, it writes through a null pointer.
#![allow(deprecated, invalid_value)]
pub fn after_uninit<T>() {
    assert!(std::mem::size_of::<T>() > 0);
    let _x: std::mem::ManuallyDrop<T> = unsafe { std::mem::uninitialized() };
    let p: *mut u8 = std::ptr::null_mut();
    unsafe { *p = 0 }
}
