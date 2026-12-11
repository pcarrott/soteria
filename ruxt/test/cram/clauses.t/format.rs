// Unsound: dereferences null after formatting. Formatting casts
// `<T as Display>::fmt` to a function pointer, whose type refers to the
// caller's clause `T: Display` from under the binder of the method's regions.
pub fn after_format(b: bool) -> u8 {
    let s = format!("{}", b);
    let p: *const u8 = if b { core::ptr::null() } else { s.as_ptr() };
    unsafe { *p }
}
