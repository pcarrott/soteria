// The value behind the argument may borrow from itself, and its Drop impl marks
// the type argument holding its lifetime #[may_dangle]: it is dropped at the
// end of a block around the call, which frees its pointer again.
#![feature(dropck_eyepatch)]
pub struct W<T> {
    v: Option<T>,
    p: *mut u32,
}
unsafe impl<#[may_dangle] T> Drop for W<T> {
    fn drop(&mut self) {
        unsafe { drop(Box::from_raw(self.p)) }
    }
}
pub fn new<'a>() -> W<&'a u32> {
    W {
        v: None,
        p: Box::into_raw(Box::new(0)),
    }
}
pub fn set<'a>(x: &'a mut W<&'a u32>) {
    x.v = None;
    unsafe { drop(Box::from_raw(x.p)) }
}
