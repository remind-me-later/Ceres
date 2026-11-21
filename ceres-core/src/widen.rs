//! A byte widened to a signed integer, as `i32::from` and `i64::from` give
//! it. Aeneas (`lean/`) models `From` only between integers of the same
//! signedness, so the code it takes widens through these.

/// `i32::from(x)`.
pub(crate) const fn i32_of(x: u8) -> i32 {
    x as i32
}

/// `i64::from(x)`.
pub(crate) const fn i64_of(x: u8) -> i64 {
    x as i64
}
