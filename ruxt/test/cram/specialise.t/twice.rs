// Unsound: the two values of a `Twice<T>` are distinct resources, but those of
// a `Twice<Flag>` may be equal.
pub struct Flag {
    set: bool,
}
pub fn flag(set: bool) -> Flag {
    Flag { set }
}
pub struct Twice<T> {
    a: T,
    b: T,
}
pub fn twice<T>(a: T, b: T) -> Twice<T> {
    Twice { a, b }
}
pub fn check(t: Twice<Flag>) {
    if t.a.set && t.b.set {
        unsafe { std::hint::unreachable_unchecked() }
    }
}
