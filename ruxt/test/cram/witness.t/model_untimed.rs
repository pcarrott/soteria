// Leaks the box of `y`. The model of the witness takes longer than the solver's
// timeout, which does not apply to it.
use std::rc::Rc;

pub struct S {
    x: Rc<u8>,
}

impl S {
    pub fn new(x: u8, y: u8) -> Self {
        let s = S { x: Rc::new(x) };
        std::mem::forget(Box::new(y));
        s
    }
}
