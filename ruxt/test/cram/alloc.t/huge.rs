// Reads uninitialised memory, but only after allocating at least 1 TiB, which
// may or may not succeed: no witness could show it.
pub fn huge(n: usize) -> u8 {
    if n >= 1 << 40 {
        let v: Vec<u8> = Vec::with_capacity(n);
        unsafe { *v.as_ptr() }
    } else {
        0
    }
}
