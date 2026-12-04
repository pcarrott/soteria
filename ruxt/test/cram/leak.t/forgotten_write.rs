// The value replaced behind a returned mutable reference cannot be dropped, so
// the witness forgets it.
pub struct S {
    flag: bool,
    p: *mut u32,
    v: Vec<i32>,
}
pub fn new() -> S {
    S {
        flag: false,
        p: std::ptr::null_mut(),
        v: Vec::new(),
    }
}
pub fn empty() -> Vec<i32> {
    Vec::new()
}
pub fn f(s: &mut S) -> &mut Vec<i32> {
    s.flag = true;
    &mut s.v
}
pub fn set(x: &mut S) {
    if x.flag {
        unsafe { *x.p = 0 }
    }
}
