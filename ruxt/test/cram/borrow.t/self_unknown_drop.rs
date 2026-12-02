// The value behind the argument may borrow from itself, and its drop cannot be
// run, as it frees a box of unsized contents: the call is not analysed, although
// a safe client can make it without dropping the value.
pub struct S<'a> {
    f: Box<[&'a u32]>,
    p: *mut u32,
}
pub fn new<'a>() -> S<'a> {
    S {
        f: Box::new([]),
        p: std::ptr::null_mut(),
    }
}
pub fn set<'a>(x: &'a mut S<'a>) {
    unsafe { *x.p = 0 }
}
