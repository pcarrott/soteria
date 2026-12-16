#![allow(deref_nullptr)]

pub struct Buf {
    pub len: usize,
    data: Box<[u8; 4]>,
}

impl Buf {
    pub fn new() -> Buf {
        Buf { len: 0, data: Box::new([0; 4]) }
    }

    pub fn last(&self) -> u8 {
        unsafe { *self.data.as_ptr().add(self.len) }
    }
}

pub struct Owner {
    pub b: Box<u8>,
    raw: *const u8,
}

impl Owner {
    pub fn new() -> Owner {
        let b = Box::new(1);
        let raw: *const u8 = &*b;
        Owner { b, raw }
    }

    pub fn read(&self) -> u8 {
        unsafe { *self.raw }
    }
}

#[derive(Clone, Copy)]
pub struct Idx(u8);

impl Idx {
    pub fn check(self) -> u8 {
        if self.0 == 3 {
            unsafe { *core::ptr::null::<u8>() }
        } else {
            self.0
        }
    }
}

pub struct Holder {
    pub idx: Idx,
    data: u8,
}

impl Holder {
    pub fn new() -> Holder {
        Holder { idx: Idx(3), data: 0 }
    }

    pub fn data(&self) -> u8 {
        self.data
    }
}
