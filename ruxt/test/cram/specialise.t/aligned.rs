// Unsound, but not found: the value of `T` is behind a byte in a box, at an
// offset that depends on the alignment of `T`; `Num` is aligned to 8, and the
// summaries of `Boxed<T>`, where `T` is aligned to 1, do not specialise to it.
pub struct Num {
    n: u64,
}
pub fn num(n: u64) -> Num {
    Num { n }
}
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
pub fn check(b: Boxed<Num>) {
    if b.b.tag == 1 && b.b.x.n == 42 {
        unsafe { std::hint::unreachable_unchecked() }
    }
}
