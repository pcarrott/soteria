// Unsound: `bad` writes through a null pointer. `Pin<Box<_>>` derefs through
// the `Deref` clause implied by the `DerefMut` impl of `Box`.
use std::pin::Pin;

pub struct Inner<T> {
    x: T,
    p: *mut u8,
}

pub fn new<T>(x: T) -> Pin<Box<Inner<T>>> {
    Box::pin(Inner {
        x,
        p: std::ptr::null_mut(),
    })
}

pub fn bad<T>(b: &mut Pin<Box<Inner<T>>>) {
    let inner = unsafe { b.as_mut().get_unchecked_mut() };
    unsafe { *inner.p = 0 }
}
