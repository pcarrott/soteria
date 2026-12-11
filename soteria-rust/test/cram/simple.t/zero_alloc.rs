use std::alloc::{alloc, alloc_zeroed, dealloc, realloc, Layout};

// Allocating zero bytes from the global allocator is UB
#[soteria::test]
fn alloc_zero() {
    let lay = Layout::from_size_align(0, 1).unwrap();
    let _ = unsafe { alloc(lay) };
}

#[soteria::test]
fn alloc_zeroed_zero() {
    let lay = Layout::from_size_align(0, 1).unwrap();
    let _ = unsafe { alloc_zeroed(lay) };
}

// So is reallocating to zero bytes
#[soteria::test]
fn realloc_zero() {
    let lay = Layout::from_size_align(4, 1).unwrap();
    unsafe {
        let p = alloc(lay);
        if !p.is_null() {
            let q = realloc(p, lay, 0);
            if !q.is_null() {
                dealloc(q, Layout::from_size_align(0, 1).unwrap());
            }
        }
    }
}

// An allocation of a non-zero size is fine
#[soteria::test]
fn alloc_one() {
    let lay = Layout::from_size_align(1, 1).unwrap();
    unsafe {
        let p = alloc(lay);
        if !p.is_null() {
            dealloc(p, lay);
        }
    }
}
