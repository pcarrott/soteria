// A value that is borrowed mutably before it is moved into the block around
// the call stays mutable outside of it.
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
    n: u8,
}
pub fn new<'a>() -> D<'a> {
    D {
        r: None,
        o: Owner {
            p: Box::into_raw(Box::new(0)),
        },
        n: 0,
    }
}
pub fn touch(x: &mut D<'_>) {
    x.n = 1
}
pub fn set<'a>(x: &'a mut D<'a>) {
    if x.n == 1 {
        unsafe { drop(Box::from_raw(x.o.p)) }
    }
}
