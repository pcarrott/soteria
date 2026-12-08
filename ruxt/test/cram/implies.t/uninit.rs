// The uninitialised buffer is split by the write of its first byte.
use std::alloc::{alloc, dealloc, Layout};
use std::mem::MaybeUninit;

pub struct Buf {
    ptr: *mut u8,
}

impl Buf {
    pub fn new() -> Self {
        let ptr = unsafe { alloc(Layout::new::<[u8; 2]>()) };
        if ptr.is_null() {
            std::process::abort()
        }
        Buf { ptr }
    }

    pub fn reset(&mut self) {
        unsafe {
            self.ptr.write(1);
            *(self.ptr as *mut MaybeUninit<u8>) = MaybeUninit::uninit();
        }
    }
}

impl Drop for Buf {
    fn drop(&mut self) {
        unsafe { dealloc(self.ptr, Layout::new::<[u8; 2]>()) }
    }
}
