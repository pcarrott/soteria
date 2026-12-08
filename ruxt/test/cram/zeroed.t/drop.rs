// Unsound: drops a zeroed value of a type variable, whose drop may rely on an
// invariant that zeros break.
pub fn drop_zeroed<T>() {
    assert!(std::mem::size_of::<T>() > 0);
    let _t: T = unsafe { std::mem::zeroed() };
}
