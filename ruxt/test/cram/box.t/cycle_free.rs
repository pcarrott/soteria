// As in cycle.rs, but a node also owns a box, which is freed the first time the
// cycle is dropped, and freed again the second time.
pub struct List {
    head: Option<Box<Node>>,
}
struct Node {
    a: Option<Box<u32>>,
    next: Option<Box<Node>>,
}
pub fn new() -> List {
    List {
        head: Some(Box::new(Node {
            a: Some(Box::new(0)),
            next: None,
        })),
    }
}
// Makes the head its own next node, writing the pointer to it in place
pub fn cycle(l: &mut List) {
    if let Some(b) = l.head.as_mut() {
        let p: *mut Node = &mut **b;
        unsafe { *(std::ptr::addr_of_mut!((*p).next) as *mut *mut Node) = p };
    }
}
