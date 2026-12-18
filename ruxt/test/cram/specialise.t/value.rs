// Unsound: a `Holder<Flag>` is only built by specialising the summary of
// `Holder<T>` with a summary of `Flag`.
pub struct Flag {
    set: bool,
}
pub fn flag(set: bool) -> Flag {
    Flag { set }
}
pub struct Holder<T> {
    x: T,
}
pub fn hold<T>(x: T) -> Holder<T> {
    Holder { x }
}
pub fn check(h: Holder<Flag>) {
    if h.x.set {
        unsafe { std::hint::unreachable_unchecked() }
    }
}
