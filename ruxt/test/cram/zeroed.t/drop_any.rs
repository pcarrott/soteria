// Unsound: drops a zeroed value of a type variable of any size; even a
// zero-sized one may have a drop that relies on how its values are made.
pub fn drop_zeroed<T>() {
    let _t: T = unsafe { std::mem::zeroed() };
}
