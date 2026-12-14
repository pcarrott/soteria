// The list is learned after the place of the node ends, without dropping the
// data that the list owns: the data is leaked, and the witness keeps the list,
// as dropping it would write to the freed node.
use std::mem::MaybeUninit;
pub struct Node {
    next: *mut Node,
    linked: bool,
    data: MaybeUninit<Box<u8>>,
}
pub fn node(x: u8) -> Node {
    Node {
        next: std::ptr::null_mut(),
        linked: false,
        data: MaybeUninit::new(Box::new(x)),
    }
}
impl Drop for Node {
    fn drop(&mut self) {
        if !self.linked {
            unsafe { self.data.assume_init_drop() }
        }
    }
}
pub struct List {
    first: *mut Node,
}
pub fn list() -> List {
    List {
        first: std::ptr::null_mut(),
    }
}
impl List {
    pub fn prepend(&mut self, n: &mut Node) {
        n.next = self.first;
        n.linked = true;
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
