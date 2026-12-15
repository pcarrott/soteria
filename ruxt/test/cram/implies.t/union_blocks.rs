#![allow(deref_nullptr)]
use std::mem::MaybeUninit;

pub struct Byte(MaybeUninit<u8>);

pub fn uninit() -> Byte {
    Byte(MaybeUninit::uninit())
}

pub fn init() -> Byte {
    Byte(MaybeUninit::new(5))
}

impl Byte {
    pub fn check(&self) {
        if unsafe { self.0.assume_init() } == 5 {
            unsafe { *core::ptr::null::<u8>() };
        }
    }
}
