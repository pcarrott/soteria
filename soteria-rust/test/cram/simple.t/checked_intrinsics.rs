#![feature(core_intrinsics)]
use std::intrinsics::{add_with_overflow, mul_with_overflow, sub_with_overflow};

fn main() {
    let x: u8 = 200;
    assert!(add_with_overflow(x, 100) == (44, true));
    assert!(add_with_overflow(x, 55) == (255, false));
    let y: i8 = -100;
    assert!(sub_with_overflow(y, 100) == (56, true));
    assert!(mul_with_overflow(y, 2) == (56, true));
}
