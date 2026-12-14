// Unsound: `four` dereferences a null pointer for `new(2)`. The value of `new`
// is a product that implications cannot learn, so its summary ties it to a
// fresh variable by an equation: `three` is safe only if the summary keeps it.
pub struct W(u32);

pub fn new(a: u16) -> W {
    W((a as u32) * (a as u32))
}

impl W {
    pub fn three(&self) -> u8 {
        if self.0 == 3 {
            unsafe { *(0usize as *const u8) }
        } else {
            0
        }
    }

    pub fn four(&self) -> u8 {
        if self.0 == 4 {
            unsafe { *(0usize as *const u8) }
        } else {
            0
        }
    }
}
