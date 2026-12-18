// Sound: a `Token<Holder<T>>` is only built by consuming a `Holder<T>`, which
// is never built for a zero-sized `T`.
use std::marker::PhantomData;
pub struct Holder<T> {
    x: T,
}
pub fn hold<T>(x: T) -> Holder<T> {
    assert!(std::mem::size_of::<T>() != 0);
    Holder { x }
}
pub struct Token<T> {
    p: PhantomData<T>,
}
pub fn consume<T>(x: T) -> Token<T> {
    drop(x);
    Token { p: PhantomData }
}
pub fn check<T>(_t: Token<Holder<T>>) {
    if std::mem::size_of::<T>() == 0 {
        unsafe { std::hint::unreachable_unchecked() }
    }
}
