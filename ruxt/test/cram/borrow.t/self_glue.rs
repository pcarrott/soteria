// The value behind the argument may borrow from itself, but its drop does not
// use its lifetime: it is dropped at the end of a block around the call, which
// frees its pointer again.
pub struct Owner {
    p: *mut u32,
}
impl Drop for Owner {
    fn drop(&mut self) {
        unsafe { drop(Box::from_raw(self.p)) }
    }
}
pub struct D<'a> {
    r: Option<&'a u32>,
    o: Owner,
}
pub fn new<'a>() -> D<'a> {
    D {
        r: None,
        o: Owner {
            p: Box::into_raw(Box::new(0)),
        },
    }
}
pub fn set<'a>(x: &'a mut D<'a>) {
    x.r = None;
    unsafe { drop(Box::from_raw(x.o.p)) }
}
