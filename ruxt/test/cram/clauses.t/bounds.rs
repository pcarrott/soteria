// Unsound: `bad_bounded` writes through a null pointer; its witness implements
// the derivable traits of its bounds and their supertraits. `dup` clones before
// the same write: the analysis gives up on the call. `bad_rhs` is skipped for
// its bound with another right-hand side, and `bad_array` for its const generic.
pub fn bad_bounded<T: Clone + Ord>(_x: T) {
    unsafe { *std::ptr::null_mut::<u8>() = 0 }
}

pub fn dup<T: Clone>(x: &T) -> T {
    let y = x.clone();
    unsafe { *std::ptr::null_mut::<u8>() = 0 };
    y
}

pub fn bad_rhs<T: PartialEq<u8>>(_x: T) {
    unsafe { *std::ptr::null_mut::<u8>() = 0 }
}

pub fn bad_array<const N: usize>(_x: [u8; N]) {
    unsafe { *std::ptr::null_mut::<u8>() = 0 }
}
