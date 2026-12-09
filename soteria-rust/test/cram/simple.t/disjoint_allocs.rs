// Distinct allocations do not overlap, so an address within one is never the
// start of another
#[soteria::test]
fn disjoint_allocs() {
    let a = [0u8; 16];
    let b: u8 = 0;
    let n: usize = soteria::nondet_bytes();
    let pa = &a as *const [u8; 16] as usize;
    let pb = &b as *const u8 as usize;
    if n < 16 {
        assert!(pa.wrapping_add(n) != pb);
    }
}
