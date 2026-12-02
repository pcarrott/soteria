// The trait object binds a region of its own, which the signature names and the
// body does not: the values of the two types are the same.
pub struct S {
    f: Option<Box<dyn for<'r> Fn(&'r u32)>>,
    p: *mut u32,
}
pub fn new() -> S {
    S {
        f: None,
        p: std::ptr::null_mut(),
    }
}
pub fn set(x: &mut S) {
    unsafe { *x.p = 0 }
}
