use std::marker::PhantomData;
use std::mem::{size_of, transmute};
use std::num::NonZero;
use std::ptr::NonNull;

#[repr(transparent)]
struct Wrapper(Box<u32>, PhantomData<u8>);

#[soteria::test]
fn option<T>() {
    assert!(size_of::<Option<Box<T>>>() == size_of::<Box<T>>());
    assert!(size_of::<Option<&T>>() == size_of::<&T>());
    assert!(size_of::<Option<NonNull<T>>>() == size_of::<NonNull<T>>());
    assert!(size_of::<Option<fn(T)>>() == size_of::<fn(T)>());
    assert!(size_of::<Option<NonZero<u32>>>() == 4);
    assert!(size_of::<Option<NonZero<i8>>>() == 1);
    assert!(size_of::<Option<Wrapper>>() == size_of::<Wrapper>());
    let none: Option<Box<T>> = None;
    assert!(unsafe { transmute::<Option<Box<T>>, *mut T>(none) }.is_null());
    assert!(unsafe { transmute::<Option<NonZero<u32>>, u32>(None) } == 0);
    assert!(unsafe { transmute::<i8, Option<NonZero<i8>>>(-1) }.is_some());
}

#[soteria::test]
fn result<T>() {
    assert!(size_of::<Result<NonZero<i32>, ()>>() == 4);
    assert!(size_of::<Result<(), &T>>() == size_of::<&T>());
    assert!(size_of::<Result<Box<T>, PhantomData<T>>>() == size_of::<Box<T>>());
    let n = NonZero::new(7i32).unwrap();
    assert!(unsafe { transmute::<NonZero<i32>, Result<NonZero<i32>, ()>>(n) }.is_ok());
    let x = 5u8;
    assert!(unsafe { transmute::<&u8, Result<(), &u8>>(&x) }.is_err());
}

struct Unit;

enum Maybe<T> {
    Just(Box<T>),
    Nothing,
}

enum Either<'a, T> {
    Left(Unit),
    Right(&'a T),
}

#[repr(u8)]
enum Tagged<T> {
    Nothing,
    Just(Box<T>),
}

#[repr(C)]
enum COption<T> {
    Nothing,
    Just(Box<T>),
}

#[soteria::test]
fn option_like<T: 'static>() {
    assert!(size_of::<Maybe<T>>() == size_of::<Box<T>>());
    assert!(size_of::<Either<'static, T>>() == size_of::<&T>());
    let nothing: Maybe<T> = Maybe::Nothing;
    assert!(unsafe { transmute::<Maybe<T>, *mut T>(nothing) }.is_null());
}

#[soteria::test]
fn not_option_like<T>() {
    assert!(size_of::<Tagged<T>>() > size_of::<Box<T>>());
    assert!(size_of::<COption<T>>() > size_of::<Box<T>>());
    assert!(size_of::<Option<std::cell::UnsafeCell<&T>>>() > size_of::<&T>());
}
