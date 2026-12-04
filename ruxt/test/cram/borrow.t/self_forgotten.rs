// The output borrows from the value behind the argument, which borrows from
// itself, and its drop cannot be run: it is forgotten within the block, before
// the value is dropped.
pub struct S<'a> {
    r: Option<&'a u32>,
    b: Box<u32>,
}
pub struct K<'a> {
    v: Vec<u32>,
    r: &'a u32,
}
pub struct Flag {
    set: bool,
}
pub fn new<'a>() -> S<'a> {
    S {
        r: None,
        b: Box::new(0),
    }
}
pub fn flag() -> Flag {
    Flag { set: false }
}
pub fn get<'a>(x: &'a mut S<'a>, f: &mut Flag) -> K<'a> {
    f.set = true;
    K {
        v: Vec::new(),
        r: &*x.b,
    }
}
pub fn check(f: &mut Flag) {
    if f.set {
        unsafe { std::hint::unreachable_unchecked() }
    }
}
