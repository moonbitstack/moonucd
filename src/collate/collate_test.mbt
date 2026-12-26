///|
test "version is 17.0.0" {
  assert_eq(@collate.version(), "17.0.0")
}

///|
fn decode_slice(cps : Bytes, bounds : Bytes, idx : Int32) -> String {
  let lo = @trie.u16_le(bounds, idx * 2)
  let hi = @trie.u16_le(bounds, (idx + 1) * 2)
  let sb = StringBuilder()
  for k in lo..<hi {
    sb.write_char(@trie.u24_le(cps, k * 3).unsafe_to_char())
  }
  sb.to_string()
}

///|
test "official CollationTest_NON_IGNORABLE_SHORT.txt monotonic order and sort_key == compare_uca" {
  assert_eq(uca_non_ignorable_source_count, 208070)
  for p in 0..<ni_pair_count {
    let a = decode_slice(ni_cps, ni_bounds, p * 2)
    let b = decode_slice(ni_cps, ni_bounds, p * 2 + 1)
    let ka = @collate.sort_key(a, strength=Tertiary, alternate=NonIgnorable)
    let kb = @collate.sort_key(b, strength=Tertiary, alternate=NonIgnorable)
    let cmp = @collate.compare_uca(
      a,
      b,
      strength=Tertiary,
      alternate=NonIgnorable,
    )
    assert_true(cmp <= 0)
    assert_eq(ka.lexical_compare(kb), cmp)
  }
}

///|
test "official CollationTest_SHIFTED_SHORT.txt monotonic order and sort_key == compare_uca" {
  assert_eq(uca_shifted_source_count, 229860)
  for p in 0..<sh_pair_count {
    let a = decode_slice(sh_cps, sh_bounds, p * 2)
    let b = decode_slice(sh_cps, sh_bounds, p * 2 + 1)
    let ka = @collate.sort_key(a, strength=Quaternary, alternate=Shifted)
    let kb = @collate.sort_key(b, strength=Quaternary, alternate=Shifted)
    let cmp = @collate.compare_uca(a, b, strength=Quaternary, alternate=Shifted)
    assert_true(cmp <= 0)
    assert_eq(ka.lexical_compare(kb), cmp)
  }
}

///|
priv struct SwedishTailoring {}

///|
impl @collate.Tailoring for SwedishTailoring with fn tailor_ces(_, ch, base) {
  // Place 'a' after Latin 'z' (primary 0x3000 > 'z' primary).
  if ch == 'a' {
    [{ l1: 0x3000, l2: 0x0020, l3: 0x0002, variable: false, }]
  } else {
    base
  }
}

///|
test "strengths, numeric u-kn, backwards secondary, Tailoring and uca_find" {
  // Primary ignores accents & case; Secondary distinguishes accents; Tertiary distinguishes case.
  assert_eq(@collate.compare_uca("café", "CAFE", strength=Primary), 0)
  assert_true(@collate.compare_uca("cafe", "café", strength=Secondary) < 0)
  assert_eq(@collate.compare_uca("café", "CAFÉ", strength=Secondary), 0)
  assert_true(@collate.compare_uca("café", "CAFÉ", strength=Tertiary) < 0)
  // Natural numeric collation u-kn: "v2" < "v10"
  assert_true(@collate.compare_uca("v2", "v10", numeric=false) > 0)
  assert_true(@collate.compare_uca("v2", "v10", numeric=true) < 0)
  assert_eq(
    @collate.compare_uca("item02", "item2", numeric=true, strength=Primary),
    0,
  )
  // Shifted ignores punctuation at Primary/Secondary/Tertiary
  assert_eq(
    @collate.compare_uca("a-b", "ab", strength=Primary, alternate=Shifted),
    0,
  )
  // Open Tailoring contract
  let t : &@collate.Tailoring = SwedishTailoring::{ }
  assert_true(@collate.compare_uca("a", "z") < 0)
  assert_true(@collate.compare_uca("a", "z", tailoring=t) > 0)
  // Asymmetric collation substring search (UTS #10 §8)
  assert_eq(
    @collate.uca_find("Hello Café World", "cafe", strength=Primary),
    Some((6, 10)),
  )
  assert_eq(
    @collate.uca_find("Hello Café World", "cafe", strength=Secondary),
    None,
  )
  assert_eq(
    @collate.uca_find(
      "Hello Café World",
      "Caf\u{0065}\u{0301}",
      strength=Tertiary,
    ),
    Some((6, 10)),
  )
}
