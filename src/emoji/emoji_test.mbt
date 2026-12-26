///|
test "version is 17.0.0" {
  assert_eq(@emoji.version(), "17.0.0")
}

///|
test "every fully-qualified sequence in emoji-test.txt is recognized as RGI" {
  let count = fq_bounds.length() / 2 - 1
  assert_eq(count, emoji_case_count)
  for i in 0..<count {
    let lo = @trie.u16_le(fq_bounds, i * 2)
    let hi = @trie.u16_le(fq_bounds, (i + 1) * 2)
    let sb = StringBuilder()
    for k in lo..<hi {
      sb.write_char(@trie.u24_le(fq_cps, k * 3).unsafe_to_char())
    }
    let s = sb.to_string()
    assert_true(@emoji.is_rgi_emoji(s))
    assert_eq(@emoji.emoji_prefix(s), Some(s.length()))
  }
}

///|
test "classify_emoji distinguishes all 6 UTS #51 RGI categories" {
  assert_eq(@emoji.classify_emoji("😀"), Some(@emoji.Basic))
  assert_eq(@emoji.classify_emoji("1\u{FE0F}\u{20E3}"), Some(@emoji.Keycap))
  assert_eq(@emoji.classify_emoji("🇨🇳"), Some(@emoji.Flag))
  // England subflag tag sequence
  assert_eq(
    @emoji.classify_emoji(
      "\u{1F3F4}\u{E0067}\u{E0062}\u{E0065}\u{E006E}\u{E0067}\u{E007F}",
    ),
    Some(@emoji.TagFlag),
  )
  assert_eq(@emoji.classify_emoji("👋🏽"), Some(@emoji.ModifierSeq))
  assert_eq(
    @emoji.classify_emoji("👨‍👩‍👧‍👦"),
    Some(@emoji.ZwjSeq),
  )
}

///|
test "malformed and non-RGI sequences are rejected" {
  assert_true(!@emoji.is_rgi_emoji(""))
  assert_true(!@emoji.is_rgi_emoji("A"))
  assert_true(!@emoji.is_rgi_emoji("😀\u{200D}"))
  assert_true(!@emoji.is_rgi_emoji("😀\u{200D}😀"))
  assert_true(!@emoji.is_rgi_emoji("\u{1F1E6}"))
  assert_eq(@emoji.emoji_prefix("hello"), None)
  let s = "👨‍👩‍👧‍👦abc"
  assert_eq(@emoji.emoji_prefix(s), Some("👨‍👩‍👧‍👦".length()))
}
