// The leaked `Box` is found within the default solver timeout: the locations
// of the allocations are distinct, which a candidate model satisfies.
use std::rc::Rc;
pub struct Cell {
    inner: Rc<Box<u8>>,
}
impl Cell {
    pub fn new(x: u8, y: u8) -> Self {
        std::mem::forget(Box::new(y));
        Self {
            inner: Rc::new(Box::new(x)),
        }
    }
}
