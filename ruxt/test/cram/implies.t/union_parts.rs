// Unsound: the value moved into a node is never dropped, so it leaks.
// Implications between the summaries of a node compare two unions of its type
// variable, which the solver cannot encode, so they are checked part by part.
use std::mem::MaybeUninit;
use std::ptr;

pub struct Node<T> {
    pub next: *mut Node<T>,
    pub data: MaybeUninit<T>,
}

impl<T> Node<T> {
    pub fn insert_after(&mut self, new_node: &mut Node<T>) {
        new_node.next = self.next;
        self.next = std::ptr::from_mut::<Node<T>>(new_node);
    }
}

pub fn new_node<T>(x: T) -> Node<T> {
    Node { next: ptr::null_mut(), data: MaybeUninit::new(x) }
}
