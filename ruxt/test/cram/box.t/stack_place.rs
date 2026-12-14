// The place behind a reference argument is a local variable of the witness, so
// freeing it with the heap allocator is undefined behaviour.
pub struct Node {
    pub x: u8,
}
pub fn node() -> Node {
    Node { x: 0 }
}
pub fn free(n: &mut Node) {
    unsafe { drop(Box::from_raw(n as *mut Node)) }
}
