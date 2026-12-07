// Unsound: writes out of bounds after enough iterations. `Range` iterates
// through the clauses of `Step`. The loop is bounded by the step fuel.
pub fn oob_after_loop(n: usize) {
    let mut a = [0u8; 4];
    let p = a.as_mut_ptr();
    let mut k = 0;
    for _ in 0..n {
        k += 1;
    }
    unsafe { *p.add(k) = 1 }
}
