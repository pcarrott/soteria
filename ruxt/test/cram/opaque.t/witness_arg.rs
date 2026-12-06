// Unsound: `check` writes through a null pointer when `mk` returns at least 4,
// which needs `5 < b < 10`. The witness must choose such a `b`, though the
// value does not hold it.
pub struct S(u32);
pub fn mk(a: u32, b: u32) -> S {
    if b > 5 && b < 10 { S(a) } else { S(0) }
}
pub fn check(s: &S) {
    if s.0 >= 4 {
        unsafe { *std::ptr::null_mut::<u32>() = 0 }
    }
}
