fn main() {
    let mut v: Vec<()> = Vec::with_capacity(1);
    let slots = v.spare_capacity_mut();
    slots[0].write(());
}
