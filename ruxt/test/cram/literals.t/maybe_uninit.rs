use std::mem::MaybeUninit;

pub struct Cell<T> {
    pub value: MaybeUninit<T>,
    pub init: bool,
}

impl<T> Cell<T> {
    pub fn take(self) -> Option<T> {
        if self.init {
            Some(unsafe { self.value.assume_init() })
        } else {
            None
        }
    }
}
