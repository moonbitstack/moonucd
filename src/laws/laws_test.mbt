// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
test "unicode scalar laws" {
  assert_true(@laws.law_scalar_excludes_surrogate(0x41))
  assert_true(@laws.law_scalar_excludes_surrogate(0x1F600))
  assert_true(@laws.law_ascii_is_scalar_bmp(0x7F))
}
