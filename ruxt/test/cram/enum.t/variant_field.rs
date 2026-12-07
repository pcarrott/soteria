// Summaries that read the field of a variant, here the heap pointer of `Heap`,
// are consumed with data of the other variant, `Inline`. The buffer that `grow`
// allocates leaks, but RUXt gives up on copying the elements, of a type
// variable's size.
use std::mem::{self, ManuallyDrop};
use std::ptr;

enum Data<T> {
    Inline(ManuallyDrop<[T; 2]>),
    Heap((*mut T, usize)),
}

pub struct SmallVec<T> {
    capacity: usize,
    data: Data<T>,
}

impl<T> SmallVec<T> {
    pub fn new() -> SmallVec<T> {
        unsafe {
            SmallVec {
                capacity: 0,
                data: Data::Inline(ManuallyDrop::new(mem::zeroed())),
            }
        }
    }

    fn triple_mut(&mut self) -> (*mut T, &mut usize, usize) {
        if self.capacity > 2 {
            match self.data {
                Data::Heap((ptr, ref mut len)) => (ptr, len, self.capacity),
                _ => unreachable!(),
            }
        } else {
            match self.data {
                Data::Inline(ref mut a) => (a.as_mut_ptr(), &mut self.capacity, 2),
                _ => unreachable!(),
            }
        }
    }

    pub fn push(&mut self, value: T) {
        unsafe {
            let (_, &mut len, cap) = self.triple_mut();
            if len == cap {
                self.reserve(1);
            }
            let (ptr, len_ptr, _) = self.triple_mut();
            *len_ptr = len + 1;
            ptr::write(ptr.add(len), value);
        }
    }

    pub fn grow(&mut self, new_cap: usize) {
        unsafe {
            let (ptr, &mut len, cap) = self.triple_mut();
            if new_cap > 2 && new_cap != cap {
                let mut vec = Vec::with_capacity(new_cap);
                let new_alloc = vec.as_mut_ptr();
                mem::forget(vec);
                ptr::copy_nonoverlapping(ptr, new_alloc, len);
                self.data = Data::Heap((new_alloc, len));
                self.capacity = new_cap;
            }
        }
    }

    pub fn reserve(&mut self, additional: usize) {
        let (_, &mut len, cap) = self.triple_mut();
        if cap - len < additional {
            let new_cap = len
                .checked_add(additional)
                .and_then(usize::checked_next_power_of_two)
                .unwrap_or(usize::MAX);
            self.grow(new_cap);
        }
    }
}
