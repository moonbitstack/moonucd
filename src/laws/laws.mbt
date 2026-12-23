// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
/// Valid Unicode scalar values exclude UTF-16 surrogates (U+D800..U+DFFF).
pub fn law_scalar_excludes_surrogate(
  cp : Int32,
) -> Bool where {
  proof_require: cp >= 0 && cp <= 0x10FFFF && (cp < 0xD800 || cp > 0xDFFF),
  proof_ensure: res => res == true,
} {
  !(cp >= 0xD800 && cp <= 0xDFFF)
}

///|
/// Every ASCII code point is both a scalar value and inside the BMP.
pub fn law_ascii_is_scalar_bmp(
  cp : Int32,
) -> Bool where {
  proof_require: cp >= 0 && cp <= 0x7F,
  proof_ensure: res => res == true,
} {
  cp <= 0xFFFF && (cp < 0xD800 || cp > 0xDFFF)
}
