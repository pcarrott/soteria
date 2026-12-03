// Methods of inherent impls are analysed like free functions
struct Counter;

impl Counter {
    fn manifest(&self, x: i32) -> i32 {
        let mut z = x;
        z /= z - x; // always a division by zero
        z
    }
}
