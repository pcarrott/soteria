fn main() {
    // An integer of any type is cast to a pointer as a usize
    let p: *const u8 = 0 as _;
    assert!(p.is_null());
    let p = -1i8 as *const u8;
    assert!(p as usize == usize::MAX);
    let p = 300u16 as *const u8;
    assert!(p as usize == 300);
}
