// The values behind the arguments borrow from each other, so their lifetimes
// outlive each other and each borrows from itself: neither is used after the
// call.
use std::cell::Cell;
pub struct Node<'a> {
    next: Cell<Option<&'a u32>>,
    v: u32,
}
pub fn node<'a>() -> Node<'a> {
    Node {
        next: Cell::new(None),
        v: 0,
    }
}
pub fn tie<'a, 'b>(x: &'a Node<'b>, y: &'b Node<'a>) {
    x.next.set(Some(&y.v));
    y.next.set(Some(&x.v));
}
