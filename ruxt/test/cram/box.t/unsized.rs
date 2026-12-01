// A box with unsized contents is not supported: it is split into its contents,
// which have no summaries, so the check is never reached.
pub fn boxed() -> Box<[u8]> {
    Box::new([1u8, 2])
}
pub fn check(b: Box<[u8]>) {
    if b.len() == 2 {
        unsafe { std::hint::unreachable_unchecked() }
    }
}
