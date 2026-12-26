///|
/// FNV-1a over the results for every scalar value, the digest the same
/// walk over Python 3.15's `unicodedata` and `str` (Unicode 17.0.0) gives.
fn digest(each : (Char, Array[Int32]) -> Unit) -> UInt32 {
  let mut h : UInt32 = 0x811C9DC5
  let buf = []
  for cp in 0..<0x110000 {
    if cp >= 0xD800 && cp <= 0xDFFF {
      continue
    }
    buf.clear()
    each(cp.unsafe_to_char(), buf)
    for x in buf {
      h = (h ^ x.reinterpret_as_uint()) * 0x01000193
    }
  }
  h
}

///|
fn spelled(s : String, out : Array[Int32]) -> Unit {
  let chars = s.iter().collect()
  out.push(chars.length())
  for ch in chars {
    out.push(ch.to_int())
  }
}

///|
let category_order : Array[String] = [
  "Lu", "Ll", "Lt", "Lm", "Lo", "Mn", "Mc", "Me", "Nd", "Nl", "No", "Pc", "Pd", "Ps",
  "Pe", "Pi", "Pf", "Po", "Sm", "Sc", "Sk", "So", "Zs", "Zl", "Zp", "Cc", "Cf", "Cs",
  "Co", "Cn",
]

///|
test "category agrees with Python on every code point" {
  let d = digest((ch, out) => {
    let name = @moonucd.category(ch).to_string()
    out.push(category_order.search(name).unwrap())
  })
  assert_eq(d, 3386982449)
}

///|
test "numeric type agrees with Python on every code point" {
  let d = digest((ch, out) => {
    out.push(
      match @moonucd.numeric(ch) {
        Some(Decimal) => 1
        Some(Digit) => 2
        Some(Numeric) => 3
        None => 0
      },
    )
  })
  assert_eq(d, 1227254506)
}

///|
test "upper agrees with str.upper on every code point" {
  let d = digest((ch, out) => spelled(@moonucd.upper(ch.to_string()), out))
  assert_eq(d, 622818959)
}

///|
test "lower agrees with str.lower on every code point" {
  let d = digest((ch, out) => spelled(@moonucd.lower(ch.to_string()), out))
  assert_eq(d, 2431480720)
}

///|
test "title agrees with str.title on every code point" {
  let d = digest((ch, out) => spelled(@moonucd.title(ch.to_string()), out))
  assert_eq(d, 1720932071)
}

///|
test "fold agrees with str.casefold on every code point" {
  let d = digest((ch, out) => spelled(@moonucd.fold(ch.to_string()), out))
  assert_eq(d, 2760943162)
}

///|
test "emoji properties agree with emoji-data.txt on every code point" {
  let d = digest((ch, out) => {
    out.push(if @moonucd.has(ch, Emoji) { 1 } else { 0 })
    out.push(if @moonucd.has(ch, EmojiPresentation) { 1 } else { 0 })
    out.push(if @moonucd.has(ch, EmojiModifier) { 1 } else { 0 })
    out.push(if @moonucd.has(ch, EmojiModifierBase) { 1 } else { 0 })
    out.push(if @moonucd.has(ch, EmojiComponent) { 1 } else { 0 })
    out.push(if @moonucd.has(ch, ExtendedPictographic) { 1 } else { 0 })
  })
  assert_eq(d, 3592936711)
}

///|
test "emoji properties on the usual suspects" {
  assert_true(@moonucd.has('#', Emoji))
  assert_true(!@moonucd.has('#', EmojiPresentation))
  assert_true(@moonucd.has('\u{1F600}', EmojiPresentation))
  assert_true(@moonucd.has('\u{1F3FB}', EmojiModifier))
  assert_true(@moonucd.has('☝', EmojiModifierBase))
  assert_true(@moonucd.has('#', EmojiComponent))
  assert_true(!@moonucd.has('a', EmojiComponent))
  assert_true(@moonucd.has('©', ExtendedPictographic))
}

///|
test "full mappings change length" {
  assert_eq(@moonucd.upper("straße"), "STRASSE")
  assert_eq(@moonucd.fold("Straße"), "strasse")
  assert_eq(@moonucd.lower("İ"), "i̇")
  assert_eq(@moonucd.title("ǆ"), "ǅ")
  assert_eq(@moonucd.upper("ﬃ"), "FFI")
}

///|
test "final sigma" {
  assert_eq(@moonucd.lower("ΟΔΟΣ"), "οδος")
  assert_eq(@moonucd.lower("ΟΔΟΣ ΟΔΟΣ"), "οδος οδος")
  assert_eq(@moonucd.lower("Σ"), "σ")
  assert_eq(@moonucd.lower("ΣΑ"), "σα")
  assert_eq(@moonucd.lower("Α.Σ'"), "α.ς'")
}

///|
test "properties" {
  assert_true(@moonucd.has('a', Alphabetic))
  assert_true(@moonucd.has('中', Alphabetic))
  assert_true(!@moonucd.has('1', Alphabetic))
  assert_true(@moonucd.has('A', Uppercase))
  assert_true(@moonucd.has('ª', Lowercase))
  assert_true(@moonucd.has('\u{3000}', WhiteSpace))
  assert_true(!@moonucd.has('\u{1C}', WhiteSpace))
  assert_true(@moonucd.has('_', XidContinue))
  assert_true(!@moonucd.has('_', XidStart))
  assert_true(@moonucd.has('\u{10FFFF}', NoncharacterCodePoint))
}

///|
test "bidi and category" {
  assert_true(@moonucd.bidi('\u{1C}') == B)
  assert_true(@moonucd.bidi(' ') == WS)
  assert_true(@moonucd.bidi('א') == R)
  assert_eq(@moonucd.category('\u{E000}').to_string(), "Co")
  assert_eq(@moonucd.category('\u{10FFFF}').to_string(), "Cn")
  assert_eq(@moonucd.category('ǅ').to_string(), "Lt")
  assert_true(@moonucd.version() == "17.0.0")
}

///|
test "simple folding agrees with CaseFolding.txt on every code point" {
  let d = digest((ch, out) => out.push(@moonucd.simple_fold(ch).to_int()))
  assert_eq(d, simple_fold_digest)
}

///|
test "every C and S entry folds as the file writes it" {
  for i, from in simple_fold_from {
    let ch = from.unsafe_to_char()
    assert_eq(@moonucd.simple_fold(ch).to_int(), simple_fold_to[i])
  }
}

///|
test "every fold class agrees with the file on every code point" {
  let d = digest((ch, out) => {
    let orbit = @moonucd.fold_orbit(ch)
    out.push(orbit.length())
    for c in orbit {
      out.push(c.to_int())
    }
  })
  assert_eq(d, fold_orbit_digest)
}

///|
test "both ends of a fold are in one class, which they share" {
  for i, from in simple_fold_from {
    let a = from.unsafe_to_char()
    let b = simple_fold_to[i].unsafe_to_char()
    let orbit = @moonucd.fold_orbit(a)
    assert_true(orbit.contains(a))
    assert_true(orbit.contains(b))
    assert_eq(orbit, @moonucd.fold_orbit(b))
  }
}

///|
test "folding on the usual suspects" {
  assert_eq(@moonucd.simple_fold('A'), 'a')
  assert_eq(@moonucd.simple_fold('a'), 'a')
  assert_eq(@moonucd.simple_fold('ς'), 'σ')
  assert_eq(@moonucd.simple_fold('ß'), 'ß')
  assert_eq(@moonucd.simple_fold('İ'), 'İ')
  assert_eq(@moonucd.fold_orbit('K'), ['K', 'k', '\u{212A}'])
  assert_eq(@moonucd.fold_orbit('ς'), ['Σ', 'ς', 'σ'])
  assert_eq(@moonucd.fold_orbit('中'), ['中'])
}

///|
test "a fold class is ascending, holds its own member, and each of its members answers the same" {
  for from in simple_fold_from {
    let orbit = @moonucd.fold_orbit(from.unsafe_to_char())
    let mut prev : Int32 = -1
    for c in orbit {
      assert_true(c.to_int() > prev)
      prev = c.to_int()
    }
    for c in orbit {
      assert_eq(@moonucd.fold_orbit(c), orbit)
    }
  }
}

///|
test "simple mappings agree with UnicodeData on every code point" {
  assert_eq(
    digest((ch, out) => out.push(@moonucd.simple_upper(ch).to_int())),
    simple_upper_digest,
  )
  assert_eq(
    digest((ch, out) => out.push(@moonucd.simple_lower(ch).to_int())),
    simple_lower_digest,
  )
  assert_eq(
    digest((ch, out) => out.push(@moonucd.simple_title(ch).to_int())),
    simple_title_digest,
  )
}

///|
test "simple mappings on the usual suspects" {
  assert_eq(@moonucd.simple_upper('a'), 'A')
  assert_eq(@moonucd.simple_upper('ǅ'), 'Ǆ')
  assert_eq(@moonucd.simple_upper('ß'), 'ß')
  assert_eq(@moonucd.simple_lower('İ'), 'i')
  assert_eq(@moonucd.simple_lower('Σ'), 'σ')
  assert_eq(@moonucd.simple_title('ǆ'), 'ǅ')
  assert_eq(@moonucd.simple_title('Ǆ'), 'ǅ')
  assert_eq(@moonucd.simple_upper('中'), '中')
  assert_eq(@moonucd.simple_lower('😀'), '😀')
}

///|
test "a full mapping of one character is the simple mapping" {
  for cp in 0..<0x110000 {
    if cp >= 0xD800 && cp <= 0xDFFF {
      continue
    }
    let ch = cp.unsafe_to_char()
    let text = ch.to_string()
    let upper = @moonucd.upper(text).iter().collect()
    if upper.length() == 1 {
      assert_eq(upper[0], @moonucd.simple_upper(ch))
    }
    let lower = @moonucd.lower(text).iter().collect()
    if lower.length() == 1 {
      assert_eq(lower[0], @moonucd.simple_lower(ch))
    }
    let title = @moonucd.title(text).iter().collect()
    if title.length() == 1 {
      assert_eq(title[0], @moonucd.simple_title(ch))
    }
  }
}

///|
test "numeric values as the UCD writes them" {
  for probe in numeric_value_probes {
    let ch = probe.0.unsafe_to_char()
    assert_eq(@moonucd.numeric_value(ch), Some(probe.1))
  }
  assert_eq(@moonucd.numeric_value('7'), Some(7.0))
  assert_eq(@moonucd.numeric_value('٣'), Some(3.0))
  assert_eq(@moonucd.numeric_value('½'), Some(0.5))
  assert_eq(@moonucd.numeric_value('五'), Some(5.0))
  assert_eq(@moonucd.numeric_value('中'), None)
  assert_eq(@moonucd.numeric_value('A'), None)
}

///|
test "a numeric value exactly when a numeric type, and no value without one" {
  let mut counted = 0
  for cp in 0..<0x110000 {
    if cp >= 0xD800 && cp <= 0xDFFF {
      continue
    }
    let ch = cp.unsafe_to_char()
    match @moonucd.numeric_value(ch) {
      Some(_) => {
        assert_true(@moonucd.numeric(ch) is Some(_))
        counted += 1
      }
      None => assert_true(@moonucd.numeric(ch) is None)
    }
  }
  assert_eq(counted, numeric_value_count)
}

///|
test "Property::of resolves long names, short aliases and LM3 variants" {
  assert_eq(@moonucd.Property::of("White_Space"), Some(@moonucd.WhiteSpace))
  assert_eq(@moonucd.Property::of("WSpace"), Some(@moonucd.WhiteSpace))
  assert_eq(@moonucd.Property::of("space"), Some(@moonucd.WhiteSpace))
  assert_eq(@moonucd.Property::of("Alpha"), Some(@moonucd.Alphabetic))
  assert_eq(@moonucd.Property::of("XIDC"), Some(@moonucd.XidContinue))
  assert_eq(
    @moonucd.Property::of("ExtPict"),
    Some(@moonucd.ExtendedPictographic),
  )
  assert_eq(
    @moonucd.Property::of("is_default_ignorable_code_point"),
    Some(@moonucd.DefaultIgnorableCodePoint),
  )
  assert_eq(@moonucd.Property::of("NoSuchProp"), None)
}

///|
test "enums derive Compare, Hash, ToJson and FromJson" {
  assert_true(@moonucd.Category::Lu < @moonucd.Category::Ll)
  assert_true(@moonucd.Bidi::L < @moonucd.Bidi::R)
  assert_true(@moonucd.Numeric::Decimal < @moonucd.Numeric::Numeric)
  assert_true(@moonucd.Property::Alphabetic < @moonucd.Property::Math)
  let cat_json = ToJson::to_json(@moonucd.Category::Lt)
  let cat_back : @moonucd.Category = @json.from_json(cat_json)
  assert_eq(cat_back, @moonucd.Category::Lt)
  let bidi_back : @moonucd.Bidi = @json.from_json(
    ToJson::to_json(@moonucd.Bidi::RLI),
  )
  assert_eq(bidi_back, @moonucd.Bidi::RLI)
  let m : Map[@moonucd.Category, Int32] = Map([])
  m[@moonucd.Category::Nd] = 10
  assert_eq(m.get(@moonucd.Category::Nd), Some(10))
}

///|
test "locale-sensitive casing (Turkic, Lithuanian, Dutch)" {
  assert_eq(@moonucd.upper_with(Turkic, "istanbul"), "\u{0130}STANBUL")
  assert_eq(@moonucd.lower_with(Turkic, "ISTANBUL"), "\u{0131}stanbul")
  assert_eq(@moonucd.lower_with(Turkic, "\u{0130}STANBUL"), "istanbul")
  assert_eq(@moonucd.lower_with(Turkic, "I\u{0307}"), "i")
  assert_eq(@moonucd.lower_with(Lithuanian, "I\u{0300}"), "i\u{0307}\u{0300}")
  assert_eq(@moonucd.lower_with(Lithuanian, "\u{00CC}"), "i\u{0307}\u{0300}")
  assert_eq(@moonucd.upper_with(Lithuanian, "i\u{0307}"), "I")
  assert_eq(@moonucd.title_with(Default, "ijsland"), "Ijsland")
  assert_eq(@moonucd.title_with(Dutch, "ijsland"), "IJsland")
  assert_eq(@moonucd.title_with(Dutch, "\u{00ED}jsland"), "\u{00CD}Jsland")
  assert_eq(@moonucd.title_with(Turkic, "istanbul"), "\u{0130}stanbul")
}

///|
test "caseless_eq matches fold equality without allocation" {
  assert_true(@moonucd.caseless_eq("Stra\u{00DF}e", "STRASSE"))
  assert_true(@moonucd.caseless_eq("Hello", "hElLo"))
  assert_true(
    @moonucd.caseless_eq(
      "\u{03A3}\u{03BF}\u{03C6}\u{03BF}\u{03C2}", "\u{03C3}\u{039F}\u{03A6}\u{039F}\u{03C3}",
    ),
  )
  assert_true(@moonucd.caseless_eq("\u{FB03}", "FFI"))
  assert_true(!@moonucd.caseless_eq("Stra\u{00DF}e", "STRASS"))
  assert_true(!@moonucd.caseless_eq("abc", "abcd"))
  assert_true(@moonucd.caseless_eq("", ""))
}

///|
test "moonknob 3-layer configs enforce Preset < Config < Flat and Wins/OnClash" {
  let base : @moonucd.WidthConfig = {
    ambiguous: 2,
    strip_ansi: true,
    tab_width: 4,
  }
  assert_eq(@moonucd.resolve_width_config().ambiguous, 1)
  assert_eq(@moonucd.resolve_width_config(config=base).ambiguous, 2)
  assert_eq(
    @moonucd.resolve_width_config(config=base, ambiguous=1).ambiguous,
    1,
  )
  assert_eq(
    @moonucd.resolve_width_config(config=base, ambiguous=1, wins=Base).ambiguous,
    2,
  )
  let warns : Array[String] = []
  let resolved = @moonucd.resolve_width_config(
    config=base,
    ambiguous=1,
    clash=@moonknob.Warn(msg => warns.push(msg)),
  )
  assert_eq(resolved.ambiguous, 1)
  assert_eq(warns.length(), 1)
  let lb = @moonucd.resolve_linebreak_config(style=Strict, break_all=true)
  assert_eq(lb.style, @moonucd.Strict)
  assert_true(lb.break_all)
  let col = @moonucd.resolve_collate_config(strength=Primary, numeric=true)
  assert_eq(col.strength, @moonucd.Primary)
  assert_true(col.numeric)
  let sec = @moonucd.resolve_security_config(
    level=SingleScript,
    check_trojan=false,
  )
  assert_eq(sec.level, @moonucd.SingleScript)
  assert_true(!sec.check_trojan)
}
