// `Cell` has no `Drop` impl, so the raw pointer it holds does not own anything:
// the value is dropped, and the box behind the pointer is leaked.
use std::cell::Cell;
pub fn new(x: i32) -> Cell<*mut i32> {
    Cell::new(Box::into_raw(Box::new(x)))
}
