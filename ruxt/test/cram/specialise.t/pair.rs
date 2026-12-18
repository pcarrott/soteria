// Unsound: a `Pair<Flag, Count>` is only built by specialising the summary of
// `Pair<A, B>` in both of its type variables, one at a time.
pub struct Flag {
    set: bool,
}
pub fn flag(set: bool) -> Flag {
    Flag { set }
}
pub struct Count {
    n: u8,
}
pub fn count(n: u8) -> Count {
    Count { n }
}
pub struct Pair<A, B> {
    a: A,
    b: B,
}
pub fn pair<A, B>(a: A, b: B) -> Pair<A, B> {
    Pair { a, b }
}
pub fn check(p: Pair<Flag, Count>) {
    if p.a.set && p.b.n == 3 {
        unsafe { std::hint::unreachable_unchecked() }
    }
}
