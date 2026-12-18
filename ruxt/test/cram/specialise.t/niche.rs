// Unsound, but not found: `Holder<T>` is not specialised to `Box<Flag>`, which
// has a null niche, unlike `T`, so that a type like `Option<T>` would not have
// the same layout once specialised; `Box<Flag>` is also aligned to 8, unlike
// `T`.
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
pub fn check(h: Holder<Box<Flag>>) {
    if h.x.set {
        unsafe { std::hint::unreachable_unchecked() }
    }
}
