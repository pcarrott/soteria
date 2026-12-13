// Two arguments built from summaries of `new_node` can disagree on the layout
// of `T`, sized in one and zero-sized in the other: such a combination is
// dropped before `insert_after` runs on it.
use std::mem::MaybeUninit;
pub struct Node<T> {
    pub next: *mut Node<T>,
    pub data: MaybeUninit<T>,
}
impl<T> Node<T> {
    pub fn insert_after(&mut self, new_node: &mut Node<T>) {
        new_node.next = self.next;
        self.next = new_node;
    }
}
pub fn new_node<T>(x: T) -> Node<T> {
    Node { next: std::ptr::null_mut(), data: MaybeUninit::new(x) }
}
