fn empty<T>() -> [Option<T>; 0] {
    []
}

fn nones<T>() -> [Option<T>; 2] {
    [const { None }; 2]
}

pub fn lens() -> usize {
    empty::<u8>().len() + nones::<u8>().len()
}
