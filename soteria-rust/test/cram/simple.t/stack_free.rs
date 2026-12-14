#[soteria::test]
fn box_from_local() {
    let mut x: u32 = 5;
    let p: *mut u32 = &mut x;
    unsafe { drop(Box::from_raw(p)) };
}
