// A list keeps a raw pointer to a node past its borrow: the node's place ends
// before the list is dropped, so the list's drop writes to freed memory.
pub struct Node {
    pub next: *mut Node,
}
pub fn node() -> Node {
    Node { next: std::ptr::null_mut() }
}
pub struct List {
    first: *mut Node,
}
pub fn list() -> List {
    List { first: std::ptr::null_mut() }
}
impl List {
    pub fn prepend(&mut self, n: &mut Node) {
        n.next = self.first;
        self.first = n;
    }
}
impl Drop for List {
    fn drop(&mut self) {
        if !self.first.is_null() {
            unsafe { (*self.first).next = std::ptr::null_mut() }
        }
    }
}
