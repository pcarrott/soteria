// Calls through a vtable pick the method of the right impl
trait Animal {
    fn legs(&self) -> u32;
    fn sound(&self) -> u32;
}

struct Dog;
struct Bird;

impl Animal for Dog {
    fn legs(&self) -> u32 {
        4
    }
    fn sound(&self) -> u32 {
        1
    }
}

impl Animal for Bird {
    fn legs(&self) -> u32 {
        2
    }
    fn sound(&self) -> u32 {
        3
    }
}

#[soteria::test]
fn dyn_ref() {
    let dog: &dyn Animal = &Dog;
    let bird: &dyn Animal = &Bird;
    assert!(dog.legs() == 4 && dog.sound() == 1);
    assert!(bird.legs() == 2 && bird.sound() == 3);
}

#[soteria::test]
fn dyn_box() {
    let animals: [Box<dyn Animal>; 2] = [Box::new(Dog), Box::new(Bird)];
    assert!(animals[0].legs() + animals[1].legs() == 6);
}

#[soteria::test]
fn dyn_wrong() {
    let bird: &dyn Animal = &Bird;
    assert!(bird.legs() == 4);
}
