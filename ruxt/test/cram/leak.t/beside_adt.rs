// Unsound: the value is leaked while the returned value holds a value whose
// type mentions its type variable.
pub enum Data<T> {
    Inline(std::mem::ManuallyDrop<T>),
    Heap(*mut T),
}
pub struct S<T> {
    data: Data<T>,
}
impl<T> S<T> {
    pub fn new(x: T) -> Self {
        Self {
            data: Data::Heap(Box::into_raw(Box::new(x))),
        }
    }
    pub fn clear(mut self) -> Self {
        if let Data::Heap(p) = self.data {
            if !p.is_null() && std::mem::size_of::<T>() != 0 {
                unsafe { std::alloc::dealloc(p as *mut u8, std::alloc::Layout::new::<T>()) };
                self.data = Data::Heap(std::ptr::null_mut());
            }
        }
        self
    }
}
impl<T> Drop for S<T> {
    fn drop(&mut self) {
        if let Data::Heap(p) = self.data {
            if !p.is_null() {
                unsafe { drop(Box::from_raw(p)) };
            }
        }
    }
}
