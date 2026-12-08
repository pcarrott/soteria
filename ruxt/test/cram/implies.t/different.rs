// Unsound: the value split by the borrow differs from the one created, so
// neither implies the other, and the write through null stays reachable.
pub struct Cell {
    inner: Box<(u8, u8)>,
}

impl Cell {
    pub fn new() -> Self {
        Self { inner: Box::new((1, 0)) }
    }

    pub fn set(&mut self) {
        let r = &mut self.inner.1;
        *r = 1;
    }

    pub fn check(&self) {
        if self.inner.1 == 1 {
            unsafe { *core::ptr::null_mut::<u8>() = 0 }
        }
    }
}
