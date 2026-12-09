use std::alloc::{alloc, dealloc, Layout};
use std::cell::Cell;
use std::ptr::{self, NonNull};

struct Footer {
    data: NonNull<u8>,
    layout: Layout,
    prev: Cell<NonNull<Footer>>,
}

struct Empty(Footer);
unsafe impl Sync for Empty {}

static EMPTY: Empty = Empty(Footer {
    data: unsafe { NonNull::new_unchecked(&EMPTY as *const Empty as *mut u8) },
    layout: Layout::new::<Footer>(),
    prev: Cell::new(unsafe { NonNull::new_unchecked(&EMPTY as *const Empty as *mut Footer) }),
});

fn empty() -> NonNull<Footer> {
    unsafe { NonNull::new_unchecked(&EMPTY.0 as *const Footer as *mut Footer) }
}

impl Footer {
    fn is_empty(&self) -> bool {
        ptr::eq(self, empty().as_ptr())
    }
}

pub struct Arena {
    footer: Cell<NonNull<Footer>>,
}

impl Arena {
    pub fn new() -> Arena {
        Arena { footer: Cell::new(empty()) }
    }

    pub fn grow(&self, size: usize) {
        if size == 0 || size % 16 != 0 {
            return;
        }
        unsafe {
            let layout = Layout::from_size_align(size + 64, 16).unwrap();
            let data = alloc(layout);
            let data = match NonNull::new(data) { Some(d) => d, None => return };
            let f = data.as_ptr().add(size) as *mut Footer;
            ptr::write(f, Footer { data, layout, prev: Cell::new(self.footer.get()) });
            self.footer.set(NonNull::new_unchecked(f));
        }
    }
}

impl Arena {
    pub fn shrink(&self) {
        let footer = self.footer.get();
        if footer == empty() {
            unsafe { dealloc(footer.as_ref().data.as_ptr(), footer.as_ref().layout) }
        }
    }
}

impl Drop for Arena {
    fn drop(&mut self) {
        unsafe {
            let mut footer = self.footer.get();
            while !footer.as_ref().is_empty() {
                let f = footer;
                footer = f.as_ref().prev.get();
                dealloc(f.as_ref().data.as_ptr(), f.as_ref().layout);
            }
        }
    }
}
