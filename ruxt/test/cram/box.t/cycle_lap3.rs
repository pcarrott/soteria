// As in cycle_drop.rs, but the Drop impl counts its runs, and only frees the
// block from the second run on: the block is freed again the third time the
// cycle is dropped.
pub struct List {
    head: Option<Box<Node>>,
}
struct Node {
    next: Option<Box<Node>>,
    p: *mut u32,
    runs: *mut u32,
}
impl Drop for Node {
    fn drop(&mut self) {
        unsafe {
            *self.runs += 1;
            if *self.runs >= 2 {
                drop(Box::from_raw(self.p))
            }
        }
    }
}
pub fn new() -> List {
    let p = Box::into_raw(Box::new(0));
    let runs = Box::into_raw(Box::new(0));
    List {
        head: Some(Box::new(Node { next: None, p, runs })),
    }
}
// Makes the head its own next node, writing the pointer to it in place
pub fn cycle(l: &mut List) {
    if let Some(b) = l.head.as_mut() {
        let p: *mut Node = &mut **b;
        unsafe { *(std::ptr::addr_of_mut!((*p).next) as *mut *mut Node) = p };
    }
}
