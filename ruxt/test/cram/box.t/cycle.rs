// The head of the list owns itself as its next node: dropping the list recurses
// until the stack overflows, which aborts the program.
pub struct List {
    head: Option<Box<Node>>,
}
struct Node {
    next: Option<Box<Node>>,
}
pub fn new() -> List {
    List {
        head: Some(Box::new(Node { next: None })),
    }
}
// Makes the head its own next node, writing the pointer to it in place
pub fn cycle(l: &mut List) {
    if let Some(b) = l.head.as_mut() {
        let p: *mut Node = &mut **b;
        unsafe { *(std::ptr::addr_of_mut!((*p).next) as *mut *mut Node) = p };
    }
}
