// As in cycle.rs, but the Drop impl of a node frees the block it points to: the
// second time the cycle is dropped, before the stack overflows, it frees the
// block again.
pub struct List {
    head: Option<Box<Node>>,
}
struct Node {
    next: Option<Box<Node>>,
    p: *mut u32,
}
impl Drop for Node {
    fn drop(&mut self) {
        unsafe { drop(Box::from_raw(self.p)) }
    }
}
pub fn new() -> List {
    let p = Box::into_raw(Box::new(0));
    List {
        head: Some(Box::new(Node { next: None, p })),
    }
}
// Makes the head its own next node, writing the pointer to it in place
pub fn cycle(l: &mut List) {
    if let Some(b) = l.head.as_mut() {
        let p: *mut Node = &mut **b;
        unsafe { *(std::ptr::addr_of_mut!((*p).next) as *mut *mut Node) = p };
    }
}
