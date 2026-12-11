use std::mem::MaybeUninit;

fn past_end(a: &[u8; 4]) -> u8 {
    unsafe { *a.as_ptr().add(5) }
}

pub fn first() -> u8 {
    past_end(&[0; 4])
}

pub fn second(b: bool) -> u8 {
    if b { past_end(&[1; 4]) } else { 0 }
}

pub fn uninit() -> u8 {
    let x = MaybeUninit::<u8>::uninit();
    unsafe { x.assume_init() }
}
