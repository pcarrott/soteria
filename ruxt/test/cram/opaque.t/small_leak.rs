// Unsound: the argument is never dropped; `T` is too small to hold a box, so
// only the witness's check of the values that it makes finds the leak.
pub fn forget<T>(x: T) {
    assert!(std::mem::size_of::<T>() == 1);
    let _ = std::mem::ManuallyDrop::new(x);
}
