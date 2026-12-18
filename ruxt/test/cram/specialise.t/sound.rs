// Sound: specialising `Holder<T>` with the summaries of `Flag` only builds
// unset flags.
pub struct Flag {
    set: bool,
}
pub fn flag() -> Flag {
    Flag { set: false }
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
