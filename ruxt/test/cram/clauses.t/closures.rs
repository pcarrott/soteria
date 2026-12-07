// Unsound: reads out of bounds for small sizes. The closures given to
// `from_fn` and `filter_map` are called through the clauses implied by their
// `FnMut` impls.
pub fn bad(n: usize) {
    let mut size = n;
    let sizes = core::iter::from_fn(|| {
        if size > 0 {
            let s = size;
            size /= 2;
            Some(s)
        } else {
            None
        }
    });
    let k = sizes.filter_map(|s| if s < 8 { Some(s) } else { None }).next();
    if let Some(k) = k {
        let a = [0u8; 4];
        unsafe { core::ptr::read(a.as_ptr().add(k)) };
    }
}
