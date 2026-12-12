// Unsound: `remove` reads the slot past the last element, which is
// uninitialised, and moves it into the slab. Dropping that value cannot be told
// apart from dropping another one by a witness, so the leaks and double drops it
// hides are not reported.
use std::alloc::{alloc, dealloc, Layout};
use std::ptr;
pub struct Slab<T> {
    len: usize,
    mem: *mut T,
}
impl<T> Slab<T> {
    pub fn new() -> Self {
        let mem = unsafe { alloc(Layout::array::<T>(3).unwrap()) as *mut T };
        assert!(!mem.is_null());
        Slab { len: 0, mem }
    }
    pub fn insert(&mut self, elem: T) {
        assert!(self.len < 2);
        unsafe { ptr::write(self.mem.add(self.len), elem) };
        self.len += 1;
    }
    pub fn remove(&mut self, offset: usize) -> T {
        assert!(offset < self.len);
        unsafe {
            let elem = ptr::read(self.mem.add(offset));
            let last = ptr::read(self.mem.add(self.len));
            ptr::write(self.mem.add(offset), last);
            self.len -= 1;
            elem
        }
    }
}
impl<T> Drop for Slab<T> {
    fn drop(&mut self) {
        unsafe {
            for i in 0..self.len {
                ptr::drop_in_place(self.mem.add(i));
            }
            dealloc(self.mem as *mut u8, Layout::array::<T>(3).unwrap());
        }
    }
}
