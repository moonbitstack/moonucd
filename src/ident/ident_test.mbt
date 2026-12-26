///|
test "version is 17.0.0" {
  assert_eq(@ident.version(), "17.0.0")
}

///|
test "all 6 UAX #31 properties match UCD 17.0.0 on every scalar value" {
  let mut h : UInt32 = 0x811C9DC5
  for cp in 0..<0x110000 {
    if cp >= 0xD800 && cp <= 0xDFFF {
      continue
    }
    let ch = cp.unsafe_to_char()
    let mut v : Int32 = 0
    if @ident.is_xid_start(ch) {
      v = v | 1
    }
    if @ident.is_xid_continue(ch) {
      v = v | 2
    }
    if @ident.is_id_start(ch) {
      v = v | 4
    }
    if @ident.is_id_continue(ch) {
      v = v | 8
    }
    if @ident.is_pattern_syntax(ch) {
      v = v | 16
    }
    if @ident.is_pattern_whitespace(ch) {
      v = v | 32
    }
    h = (h ^ v.reinterpret_as_uint()) * 0x01000193
  }
  assert_eq(h, ident_digest)
}

///|
test "ident agrees with root moonucd properties on key probes" {
  for ch in ['a', 'Z', '_', '0', 'α', '中', '+', ' ', '\u{037A}', '\u{200E}'] {
    assert_eq(@ident.is_xid_start(ch), @moonucd.has(ch, XidStart))
    assert_eq(@ident.is_xid_continue(ch), @moonucd.has(ch, XidContinue))
    assert_eq(@ident.is_id_start(ch), @moonucd.has(ch, IdStart))
    assert_eq(@ident.is_id_continue(ch), @moonucd.has(ch, IdContinue))
    assert_eq(@ident.is_pattern_syntax(ch), @moonucd.has(ch, PatternSyntax))
    assert_eq(
      @ident.is_pattern_whitespace(ch),
      @moonucd.has(ch, PatternWhiteSpace),
    )
  }
}

///|
test "is_valid_ident across Standard, Medial and NfkcClosed profiles" {
  assert_true(@ident.is_valid_ident("hello_123"))
  assert_true(@ident.is_valid_ident("变量名"))
  assert_true(!@ident.is_valid_ident(""))
  assert_true(!@ident.is_valid_ident("1abc"))
  assert_true(!@ident.is_valid_ident("_abc"))
  assert_true(!@ident.is_valid_ident("foo-bar"))
  assert_true(@ident.is_valid_ident("foo-bar", profile=Medial))
  assert_true(!@ident.is_valid_ident("foo--bar", profile=Medial))
  assert_true(!@ident.is_valid_ident("foo-", profile=Medial))
  // U+212B (ANGSTROM SIGN) is XID_Start but not NFKC-normalized (NFKC -> U+00C5).
  assert_true(@ident.is_valid_ident("\u{212B}", profile=Standard))
  assert_true(!@ident.is_valid_ident("\u{212B}", profile=NfkcClosed))
  assert_true(@ident.is_valid_ident("\u{00C5}", profile=NfkcClosed))
}
