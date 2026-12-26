///|
test "version is 17.0.0" {
  assert_eq(@security.version(), "17.0.0")
}

///|
test "skeleton and are_confusable catch Cyrillic/Latin homograph spoofing" {
  // Cyrillic small letter 'а' (U+0430) inside "pаypal" vs ASCII "paypal".
  let spoof = "p\u{0430}ypal"
  assert_eq(@security.skeleton(spoof), @security.skeleton("paypal"))
  assert_true(@security.are_confusable(spoof, "paypal"))
  assert_true(@security.are_confusable("rn", "m"))
  assert_true(!@security.are_confusable("paypal", "google"))
}

///|
test "identifier_status and identifier_type match UTS #39 tables" {
  assert_eq(@security.identifier_status('a'), @security.Allowed)
  assert_eq(@security.identifier_status('中'), @security.Allowed)
  assert_eq(@security.identifier_status('\u{202E}'), @security.Restricted)
  assert_true(@security.identifier_type('a').contains(@security.Recommended))
  assert_true(
    @security.identifier_type('\u{202E}').contains(@security.DefaultIgnorable),
  )
}

///|
test "check_mixed_script and 6-level RestrictionLevel checks" {
  assert_true(@security.check_mixed_script("paypal"))
  assert_true(!@security.check_mixed_script("p\u{0430}ypal"))
  assert_true(@security.check_mixed_script("カタカナ"))
  assert_true(@security.check_restriction("hello_123", level=AsciiOnly))
  assert_true(!@security.check_restriction("café", level=AsciiOnly))
  assert_true(@security.check_restriction("café", level=SingleScript))
  // Japanese Latin + Han + Kana is HighlyRestrictive
  assert_true(
    @security.check_restriction("Tokyo東京かな", level=HighlyRestrictive),
  )
  // Latin + Cyrillic is forbidden under ModeratelyRestrictive
  assert_true(
    !@security.check_restriction("p\u{0430}ypal", level=ModeratelyRestrictive),
  )
  assert_true(
    @security.check_restriction("p\u{0430}ypal", level=MinimallyRestrictive),
  )
  assert_true(
    @security.check_restriction("any\u{202E}thing", level=Unrestricted),
  )
}

///|
test "detect_bidi_trojan flags CVE-2021-42574 dangling RLO/LRI at exact UTF-16 offsets" {
  // Dangling RLO at offset 4.
  assert_eq(@security.detect_bidi_trojan("if (\u{202E}admin)"), [4])
  // Dangling LRI at offset 3 and RLI at offset 7 on two lines.
  assert_eq(@security.detect_bidi_trojan("ok \u{2066}x\nab \u{2067}y"), [3, 9])
  // Properly balanced LRI..PDI on a single line is clean.
  assert_eq(@security.detect_bidi_trojan("ok \u{2066}rtl\u{2069} end"), [])
  // Unmatched PDF at offset 2.
  assert_eq(@security.detect_bidi_trojan("ab\u{202C}cd"), [2])
  // SecurityConfig integration via moonknob
  assert_true(!@security.check_security("ok\u{202E}x", level=Unrestricted))
  assert_true(
    @security.check_security(
      "ok\u{202E}x",
      level=Unrestricted,
      check_trojan=false,
    ),
  )
}
