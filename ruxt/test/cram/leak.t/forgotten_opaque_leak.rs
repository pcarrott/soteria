// Unsound: `other` is leaked, although the `Cell` that holds `inner` is
// forgotten.
use std::rc::Rc;
pub struct Cell<T> {
    inner: Rc<T>,
}
impl<T> Cell<T> {
    pub fn new(inner: T, other: T) -> Self {
        std::mem::forget(other);
        Self { inner: Rc::new(inner) }
    }
}
