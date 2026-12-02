// The Drop impl lists its parameters in another order than the arguments of
// the type, and marks the argument holding the lifetime #[may_dangle]: the
// value is dropped at the end of a block around the call, which frees its
// pointer again.
#![feature(dropck_eyepatch)]
pub struct W<A, B> {
    v: Option<A>,
    u: Option<B>,
    p: *mut u32,
}
unsafe impl<B, #[may_dangle] A> Drop for W<A, B> {
    fn drop(&mut self) {
        unsafe { drop(Box::from_raw(self.p)) }
    }
}
pub fn new<'a>() -> W<&'a u32, u8> {
    W {
        v: None,
        u: None,
        p: Box::into_raw(Box::new(0)),
    }
}
pub fn set<'a>(x: &'a mut W<&'a u32, u8>) {
    x.v = None;
    unsafe { drop(Box::from_raw(x.p)) }
}
