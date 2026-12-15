pub fn read(p: *const u8) -> u8 {
    unsafe { *p }
}

pub fn write_checked(p: *mut u32) {
    if !p.is_null() {
        unsafe { *p = 1 }
    }
}
