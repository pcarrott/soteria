// The returned value may borrow from the only argument, which may borrow from
// itself, so it is not used after the call: the returned value is dropped,
// which leaks.
pub struct R<'a> {
    r: Option<&'a u32>,
    p: *mut u32,
}
pub fn none() -> Option<&'static u32> {
    None
}
pub fn mk<'a>(x: &'a mut Option<&'a u32>) -> R<'a> {
    R {
        r: None,
        p: Box::into_raw(Box::new(0)),
    }
}
