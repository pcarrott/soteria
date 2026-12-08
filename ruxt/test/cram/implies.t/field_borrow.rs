// The value of the box is split by the borrow of its field.
pub struct Cell<T> {
    inner: Box<(u8, T)>,
}

impl<T> Cell<T> {
    pub fn new(inner: T) -> Self {
        Self { inner: Box::new((1, inner)) }
    }

    pub fn get_mut(&mut self) -> &mut T {
        &mut self.inner.1
    }
}
