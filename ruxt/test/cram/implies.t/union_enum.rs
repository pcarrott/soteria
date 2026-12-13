// Unsound: `next` reads through a null pointer. The node holds a union of its
// type variable within an enum.
use std::mem::MaybeUninit;

pub struct Node<T> {
    pub next: *mut Node<T>,
    pub data: Option<MaybeUninit<T>>,
}

pub fn new<T>(x: T) -> Node<T> {
    Node {
        next: std::ptr::null_mut(),
        data: Some(MaybeUninit::new(x)),
    }
}

pub fn next<T>(n: &Node<T>) -> u8 {
    unsafe { *(n.next as *const u8) }
}
