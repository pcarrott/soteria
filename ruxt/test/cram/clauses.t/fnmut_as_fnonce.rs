// Unsound: reads out of bounds. A closure passed as `F: FnMut` is called
// through the `FnOnce` it implies.
fn call_once<G: FnOnce(usize) -> usize>(g: G) -> usize {
    g(1)
}

fn apply<F: FnMut(usize) -> usize>(f: F) -> usize {
    call_once(f)
}

pub fn bad(n: usize) {
    let k = apply(|x| x + n);
    let a = [0u8; 4];
    unsafe { core::ptr::read(a.as_ptr().add(k)) };
}
