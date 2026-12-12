// Unsound, but not found: as from_nonzero.rs, with two bytes written apart.
use std::alloc::{alloc, dealloc, Layout};
use std::mem;
pub fn from_nonzero_bytes<T>() -> Option<T> {
    if mem::size_of::<T>() == 2 {
        unsafe {
            let layout = Layout::new::<T>();
            let p = alloc(layout);
            if p.is_null() {
                return None;
            }
            *p = 0;
            *p.add(1) = 5;
            let x = (p as *mut T).read();
            dealloc(p, layout);
            Some(x)
        }
    } else {
        None
    }
}
