pub struct S<const A: usize, const N: usize> {
    masks: [usize; N],
}

impl<const A: usize, const N: usize> S<A, N> {
    const fn init_empty() -> Self {
        Self { masks: [0usize; N] }
    }
}

pub fn make() -> usize {
    S::<127, 2>::init_empty().masks[1]
}
