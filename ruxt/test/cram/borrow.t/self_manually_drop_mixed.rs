// D's drop uses its lifetime: it is wrapped in ManuallyDrop. E's drop does not:
// it is dropped at the end of the block, which frees its pointer again.
pub struct D<'a> {
    r: Option<&'a u32>,
    b: Box<u32>,
}
impl Drop for D<'_> {
    fn drop(&mut self) {}
}
pub struct Owner {
    p: *mut u32,
}
impl Drop for Owner {
    fn drop(&mut self) {
        unsafe { drop(Box::from_raw(self.p)) }
    }
}
pub struct E<'a> {
    r: Option<&'a u32>,
    o: Owner,
}
pub fn new<'a>() -> D<'a> {
    D {
        r: None,
        b: Box::new(0),
    }
}
pub fn enew<'a>() -> E<'a> {
    E {
        r: None,
        o: Owner {
            p: Box::into_raw(Box::new(0)),
        },
    }
}
pub fn set<'a, 'b>(x: &'a mut D<'a>, y: &'b mut E<'b>) {
    x.r = None;
    y.r = None;
    unsafe { drop(Box::from_raw(y.o.p)) }
}
