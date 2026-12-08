// Unsound: reads uninitialised memory, after an allocation that surely
// succeeds.
pub fn large(n: usize) -> u8 {
    if n >= 1000 {
        let v: Vec<u8> = Vec::with_capacity(n);
        unsafe { *v.as_ptr() }
    } else {
        0
    }
}
