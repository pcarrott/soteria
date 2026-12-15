#![allow(deref_nullptr)]

pub struct Slice {
    pub ptr: *const u8,
    pub len: usize,
}

impl Slice {
    pub fn first(&self) -> u8 {
        if self.len > 0 {
            unsafe { *self.ptr }
        } else {
            0
        }
    }
}

pub struct Wrap<T> {
    pub value: T,
    pub tag: u8,
}

impl<T> Wrap<T> {
    pub fn tag(&self) -> u8 {
        if self.tag == 7 {
            unsafe { *core::ptr::null::<u8>() }
        } else {
            self.tag
        }
    }
}

pub struct Pair(pub u8, pub u16);

impl Pair {
    pub fn sum(&self) -> u16 {
        if self.0 == 3 {
            unsafe { *core::ptr::null::<u16>() }
        } else {
            self.1
        }
    }
}

pub struct Hidden {
    ptr: *const u8,
}

impl Hidden {
    pub fn read(&self) -> u8 {
        unsafe { *self.ptr }
    }
}

#[non_exhaustive]
pub struct Closed {
    pub ptr: *const u8,
}

impl Closed {
    pub fn read(&self) -> u8 {
        unsafe { *self.ptr }
    }
}
