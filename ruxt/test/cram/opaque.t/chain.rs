// Sound: an `S` is only built by `mk`, whose value is below 4, as `a < b` and
// `b < 5`; the summary must keep the bound on `b`.
pub struct S(u32);
pub fn mk(a: u32, b: u32) -> S {
    if a < b && b < 5 { S(a) } else { S(0) }
}
pub fn check(s: &S) {
    if s.0 >= 4 {
        unsafe { *std::ptr::null_mut::<u32>() = 0 }
    }
}
