use std::sync::atomic::{AtomicPtr, Ordering};

static NULL: AtomicPtr<u8> = AtomicPtr::new(std::ptr::null_mut());

pub fn null() -> *mut u8 {
    NULL.load(Ordering::Relaxed)
}
