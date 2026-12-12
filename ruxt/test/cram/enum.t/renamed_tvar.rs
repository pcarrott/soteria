// Unsound: `bad` writes through a null pointer when the value holds an element.
// `new` makes it with its element type as its second type variable, and the
// summary renames it to the first, as `bad` has it.
pub struct Holder<A> {
    elem: Option<Box<A>>,
}

pub fn new<X, A>(_x: X, a: A) -> Holder<A> {
    Holder {
        elem: Some(Box::new(a)),
    }
}

pub fn bad<A>(h: &Holder<A>) {
    if h.elem.is_some() {
        unsafe { *std::ptr::null_mut::<u8>() = 0 }
    }
}
