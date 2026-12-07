// When `T` is zero-sized, the `Box` holding its value is dangling: the forgotten
// `Cell` does not reach it, but a value of a zero-sized type leaks no memory.
use std::rc::Rc;
pub struct Cell<T> {
    inner: Rc<Box<T>>,
}
impl<T> Cell<T> {
    pub fn new(inner: T) -> Self {
        Self { inner: Rc::new(Box::new(inner)) }
    }
}
