// A trait object cannot be dropped, so values that hold one are forgotten
// rather than dropped: the call to [set] is still analysed.
pub struct S<'a> {
    f: Option<Box<dyn Fn() + 'a>>,
    p: *mut u32,
}
pub fn new<'a>() -> S<'a> {
    S {
        f: None,
        p: std::ptr::null_mut(),
    }
}
pub fn set(x: &mut S<'_>) {
    unsafe { *x.p = 0 }
}
