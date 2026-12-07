// The value of `T` in the `Rc` is held by the `Cell`, which is forgotten as the
// drop of `Rc<T>` cannot be run: it is not leaked.
use std::rc::Rc;
pub struct Cell<T> {
    inner: Rc<T>,
}
impl<T> Cell<T> {
    pub fn new(inner: T) -> Self {
        Self { inner: Rc::new(inner) }
    }
}
