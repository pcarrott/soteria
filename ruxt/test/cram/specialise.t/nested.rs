// Unsound: a `Holder<Holder<T>>` is only built by specialising the summary of
// `Holder<T>` with a summary of `Holder<T>`.
pub struct Holder<T> {
    x: T,
}
pub fn hold<T>(x: T) -> Holder<T> {
    Holder { x }
}
pub fn boom<T>(_h: Holder<Holder<T>>) {
    unsafe { std::hint::unreachable_unchecked() }
}
