// Sound: a `Token<Bomb>` is only built by dropping a `Bomb`, which panics.
use std::marker::PhantomData;
pub struct Bomb {
    n: u8,
}
pub fn bomb(n: u8) -> Bomb {
    Bomb { n }
}
impl Drop for Bomb {
    fn drop(&mut self) {
        panic!()
    }
}
pub struct Token<T> {
    p: PhantomData<T>,
}
pub fn consume<T>(x: T) -> Token<T> {
    drop(x);
    Token { p: PhantomData }
}
pub fn check(_t: Token<Bomb>) {
    unsafe { std::hint::unreachable_unchecked() }
}
