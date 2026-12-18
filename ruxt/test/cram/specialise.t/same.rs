// Sound: a `Pair<A, B>` is only built as a `Pair<T, T>`, whose summaries do
// not specialise to a `Pair<u8, Wide>`, whose components differ in type.
pub struct Wide {
    w: u64,
}
pub fn wide(w: u64) -> Wide {
    Wide { w }
}
pub struct Pair<A, B> {
    a: A,
    b: B,
}
pub fn same<T>(a: T, b: T) -> Pair<T, T> {
    Pair { a, b }
}
pub fn check(_p: Pair<u8, Wide>) {
    unsafe { std::hint::unreachable_unchecked() }
}
