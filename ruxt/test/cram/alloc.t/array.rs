// The zero-sized allocation is found within the default solver timeout: a
// capacity of 0 is tried before random ones.
use std::alloc::{alloc, dealloc, Layout};
pub struct Map<V> {
    head: *mut Option<V>,
    layout: Layout,
}
impl<V> Drop for Map<V> {
    fn drop(&mut self) {
        unsafe { dealloc(self.head.cast(), self.layout) }
    }
}
impl<V> Map<V> {
    pub fn with_capacity(cap: usize) -> Self {
        unsafe {
            let layout = Layout::array::<Option<V>>(cap).unwrap();
            Self {
                head: alloc(layout).cast(),
                layout,
            }
        }
    }
}
