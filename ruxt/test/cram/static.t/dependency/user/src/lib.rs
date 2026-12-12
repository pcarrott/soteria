// Unsound: writes through the null pointer held by a static of a dependency,
// whose initial value is a null pointer constant
pub fn bad() {
    unsafe { *dep::null() = 0 }
}
