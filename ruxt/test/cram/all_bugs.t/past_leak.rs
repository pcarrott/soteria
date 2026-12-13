// Unsound: a `Handle` points into its `Holder` without borrowing it, so `get`
// reads freed memory once the holder is dropped. That drop leaks the value
// first: the use after free is only found past the leak.
use std::alloc::{dealloc, Layout};

pub struct Holder<T> {
    p: *mut Option<T>,
}

pub struct Handle<T> {
    p: *mut Option<T>,
}

impl<T> Holder<T> {
    pub fn new(v: T) -> Self {
        Holder {
            p: Box::into_raw(Box::new(Some(v))),
        }
    }

    pub fn handle(&self) -> Handle<T> {
        Handle { p: self.p }
    }
}

impl<T> Drop for Holder<T> {
    fn drop(&mut self) {
        unsafe { dealloc(self.p.cast(), Layout::new::<Option<T>>()) }
    }
}

impl<T> Handle<T> {
    pub fn get(&self) -> bool {
        unsafe { (*self.p).is_some() }
    }
}
