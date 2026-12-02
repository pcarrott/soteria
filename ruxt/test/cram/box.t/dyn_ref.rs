// A box of a reference to a trait object is dropped from its structure, without
// running a glue: its drop is still analysed, and frees the box twice.
pub struct S {
    b: Box<&'static dyn Fn()>,
}
pub fn new() -> S {
    let f: &'static dyn Fn() = &|| ();
    S { b: Box::new(f) }
}
pub fn g(s: &mut S) -> Box<&'static dyn Fn()> {
    unsafe { Box::from_raw(&mut *s.b as *mut &'static dyn Fn()) }
}
