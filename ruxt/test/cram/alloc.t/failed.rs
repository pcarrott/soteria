// Unsound: writes through the null pointer of a failed allocation.
use std::alloc::{alloc, dealloc, Layout};

pub fn first(n: usize) {
    if let Ok(layout) = Layout::from_size_align(n, 1) {
        if n > 0 {
            unsafe {
                let p = alloc(layout);
                *p = 0;
                dealloc(p, layout);
            }
        }
    }
}
