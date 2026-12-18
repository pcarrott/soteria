// Sound: the last byte of a `Pair<Num>` is the last byte of its field `x`, at
// offset 8 as `Num` is aligned to 8. The summaries of `Boxed<T>`, where `T` is
// aligned to 1, do not specialise to `Boxed<Num>`: they would place `x` at
// offset 1, with the last byte out of bounds.
pub struct Num {
    n: u64,
}
pub fn num(n: u64) -> Num {
    Num { n }
}
#[repr(C)]
struct Pair<T> {
    tag: u8,
    x: T,
}
pub struct Boxed<T> {
    b: Box<Pair<T>>,
}
pub fn boxed<T>(x: T) -> Boxed<T> {
    Boxed {
        b: Box::new(Pair { tag: 1, x }),
    }
}
pub fn last(b: &Boxed<Num>) -> u64 {
    let p = &*b.b as *const Pair<Num> as *const u8;
    let _ = unsafe { p.add(15).read() };
    b.b.x.n
}
