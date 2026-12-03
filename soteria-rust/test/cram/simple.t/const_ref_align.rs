// A constant reference to a `&str` is given as the raw bytes of the `&str`,
// which must still be aligned for it
fn main() {
    let r: &&str = &"hello";
    assert_eq!(**r, *"hello");
}
