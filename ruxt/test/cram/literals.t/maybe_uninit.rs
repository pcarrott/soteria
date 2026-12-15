#![allow(deref_nullptr)]
use std::mem::MaybeUninit;

pub struct Slot {
    pub value: MaybeUninit<u32>,
}

impl Slot {
    pub fn read(&self) -> u32 {
        unsafe { self.value.assume_init() }
    }
}

pub struct Tagged {
    pub value: MaybeUninit<u8>,
    pub init: bool,
}

impl Tagged {
    pub fn check(&self) -> u8 {
        if self.init {
            let x = unsafe { self.value.assume_init() };
            if x == 5 {
                unsafe { *core::ptr::null::<u8>() }
            } else {
                x
            }
        } else {
            0
        }
    }
}

pub struct Cell<T> {
    pub value: MaybeUninit<T>,
    pub init: bool,
}

impl<T> Cell<T> {
    pub fn take(self) -> Option<T> {
        if self.init {
            Some(unsafe { self.value.assume_init() })
        } else {
            None
        }
    }
}
