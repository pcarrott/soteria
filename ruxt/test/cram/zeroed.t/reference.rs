// Safe: Rust aborts when zeroing a type that zeros are invalid for.
pub fn zeroed_ref() -> u8 {
    let r: &u8 = unsafe { std::mem::zeroed() };
    *r
}
