// The value written behind the mutable reference output may borrow from itself,
// and its drop uses its lifetime: it is wrapped in ManuallyDrop in a block of
// its own, so the leak in the function is found.
use std::marker::PhantomData;
pub struct Owner;
impl Drop for Owner {
    fn drop(&mut self) {}
}
pub struct D<'a> {
    r: PhantomData<&'a u32>,
    o: Owner,
}
impl<'a> Drop for D<'a> {
    fn drop(&mut self) {
        let _ = self.r;
    }
}
pub fn d<'a>() -> D<'a> {
    D {
        r: PhantomData,
        o: Owner,
    }
}
pub struct S<'a> {
    d: &'a D<'a>,
}
pub fn new<'a>() -> S<'a> {
    S {
        d: Box::leak(Box::new(d())),
    }
}
pub fn get<'a>(s: &'a mut S<'a>) -> &'a mut &'a D<'a> {
    Box::leak(Box::new(0u8));
    &mut s.d
}
