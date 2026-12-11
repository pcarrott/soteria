// An in-bounds offset may reach one past the end of the allocation
#[soteria::test]
fn add_in_bounds() {
    let a = [1u32, 2, 3];
    let p = a.as_ptr();
    unsafe {
        assert_eq!(*p.add(2), 3);
        let _end = p.add(3);
    }
}

// Going further is UB, even if the pointer is never read
#[soteria::test]
fn add_out_of_bounds() {
    let a = [1u32, 2, 3];
    let p = a.as_ptr();
    let _ = unsafe { p.add(4) };
}

// A wrapping offset may leave the allocation, as long as it comes back
#[soteria::test]
fn wrapping_add_out_of_bounds() {
    let a = [1u32, 2, 3];
    let p = a.as_ptr();
    let q = p.wrapping_add(4).wrapping_sub(4);
    assert_eq!(unsafe { *q }, 1);
}

// Going below the start of the allocation is UB too
#[soteria::test]
fn sub_out_of_bounds() {
    let a = [1u32, 2, 3];
    let p = a.as_ptr();
    let _ = unsafe { p.sub(1) };
}

// So is reading below the start of the allocation
#[soteria::test]
fn read_below_start() {
    let a = [1u32, 2, 3];
    let p = a.as_ptr().wrapping_sub(1);
    let _ = unsafe { *p };
}
