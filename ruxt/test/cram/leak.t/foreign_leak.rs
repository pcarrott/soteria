// The drop of a `Vec` runs a `Drop` impl we do not have, but the leak of the
// box is still found.
pub fn new(x: i32) -> Vec<i32> {
    core::mem::forget(Box::new(x));
    Vec::new()
}
