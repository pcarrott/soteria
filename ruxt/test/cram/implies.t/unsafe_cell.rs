// The value of the box is split by the borrow of the content of its cell.
use std::cell::UnsafeCell;

pub struct Cell<T> {
    inner: Box<UnsafeCell<T>>,
}

impl<T> Cell<T> {
    pub fn new(inner: T) -> Self {
        Self { inner: Box::new(UnsafeCell::new(inner)) }
    }

    pub fn get_mut(&mut self) -> &mut T {
        unsafe { &mut *self.inner.as_ref().get() }
    }
}
