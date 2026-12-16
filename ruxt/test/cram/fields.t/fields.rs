#![allow(deref_nullptr)]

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
