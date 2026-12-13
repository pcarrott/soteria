// Unsound (emap 0.0.13, RUSTSEC-2026-0128): `Keys` has no lifetime, so it
// outlives its map, and `next` reads the freed buffer. The map's layout size
// is its capacity times the size of `Option<V>`: implications between map
// summaries learn the capacity from it, so the summaries stop growing and
// `keys` is reached.
use std::alloc::{alloc, dealloc, Layout};
use std::mem;
use std::ptr;

pub struct Map<V> {
    max: usize,
    head: *mut Option<V>,
    layout: Layout,
    initialized: bool,
}

pub struct Keys<V> {
    max: usize,
    pos: usize,
    head: *mut Option<V>,
}

impl<V> Drop for Map<V> {
    fn drop(&mut self) {
        unsafe { dealloc(self.head.cast(), self.layout) }
    }
}

impl<V: Clone> Map<V> {
    pub fn with_capacity(cap: usize) -> Self {
        unsafe {
            let layout = Layout::array::<Option<V>>(cap).unwrap();
            let ptr = alloc(layout);
            Self { max: 0, layout, head: ptr.cast(), initialized: false }
        }
    }
    pub fn with_capacity_none(cap: usize) -> Self {
        let mut m = Self::with_capacity(cap);
        for k in 0..cap {
            m.remove(k);
        }
        m.initialized = true;
        m
    }
    pub const fn capacity(&self) -> usize {
        self.layout.size() / mem::size_of::<Option<V>>()
    }
    fn assert_boundaries(&self, k: usize) {
        assert!(k < self.capacity(), "The key {k} is over the boundary {}", self.capacity());
    }
    pub fn remove(&mut self, k: usize) {
        self.assert_boundaries(k);
        unsafe { ptr::write(self.head.add(k), None) }
    }
    pub fn insert(&mut self, k: usize, v: V) {
        self.assert_boundaries(k);
        unsafe { ptr::write(self.head.add(k), Some(v)) }
        if self.max <= k {
            self.max = k + 1;
        }
    }
    pub const fn keys(&self) -> Keys<V> {
        assert!(self.initialized, "Can't keys() non-initialized Map");
        Keys { max: self.max, pos: 0, head: self.head }
    }
}

impl<V> Iterator for Keys<V> {
    type Item = usize;
    fn next(&mut self) -> Option<usize> {
        while self.pos < self.max {
            let opt = unsafe { ptr::read(self.head.add(self.pos)) };
            if opt.is_some() {
                let k = self.pos;
                self.pos += 1;
                return Some(k);
            }
            self.pos += 1;
        }
        None
    }
}
