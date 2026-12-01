// The value behind the first argument borrows from the second argument: no
// summary is inferred from it, and it is dropped first.
pub fn none() -> Option<&'static u32> {
    None
}
pub fn link<'a>(x: &mut Option<&'a u32>, y: &'a u32) {
    *x = Some(y)
}
pub fn read_opt(o: Option<&u32>) -> u32 {
    match o {
        Some(r) => *r,
        None => 0,
    }
}
