// The value replaced behind a returned mutable reference holds a box of a trait
// object, and is dropped by its glue.
pub struct S {
    f: Option<Box<dyn Fn()>>,
    flag: bool,
    p: *mut u32,
}
pub fn new() -> S {
    S {
        f: None,
        flag: false,
        p: std::ptr::null_mut(),
    }
}
pub fn none() -> Option<Box<dyn Fn()>> {
    None
}
pub fn f(s: &mut S) -> &mut Option<Box<dyn Fn()>> {
    s.flag = true;
    &mut s.f
}
pub fn set(x: &mut S) {
    if x.flag {
        unsafe { *x.p = 0 }
    }
}
