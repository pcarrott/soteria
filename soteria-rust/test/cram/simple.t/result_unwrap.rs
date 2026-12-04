fn main() {
    let r: Result<i32, i32> = Err(1);
    r.unwrap();
}
