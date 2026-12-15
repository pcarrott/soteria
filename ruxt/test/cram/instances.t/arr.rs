use std::mem::MaybeUninit;
pub unsafe trait Array {
    type Item;
    fn size() -> usize;
}
unsafe impl<T> Array for [T; 1] {
    type Item = T;
    fn size() -> usize {
        1
    }
}
unsafe impl<T> Array for [T; 2] {
    type Item = T;
    fn size() -> usize {
        2
    }
}
pub struct V<A: Array> {
    len: usize,
    data: MaybeUninit<A>,
}
impl<A: Array> V<A> {
    pub fn new() -> Self {
        V { len: 0, data: MaybeUninit::uninit() }
    }
    pub fn push(&mut self, x: A::Item) {
        // Off by one: a push into a full buffer writes past its end
        if self.len > A::size() {
            panic!("full");
        }
        unsafe { (self.data.as_mut_ptr() as *mut A::Item).add(self.len).write(x) };
        self.len += 1;
    }
}
impl<A: Array> Drop for V<A> {
    fn drop(&mut self) {
        for i in 0..self.len {
            unsafe { (self.data.as_mut_ptr() as *mut A::Item).add(i).drop_in_place() }
        }
    }
}
