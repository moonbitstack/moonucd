///|
/// The version of the Unicode Character Database the tables come from.
pub fn version() -> String {
  ucd_version
}

///|
/// Script, the writing system a character belongs to. The long name is what
/// `Show` writes; `Script::of` reads both it and the four-letter code.
#derive(Eq, Compare, Hash, Debug, ToJson, FromJson)
pub(all) enum Script {
  Adlam
  Ahom
  AnatolianHieroglyphs
  Arabic
  Armenian
  Avestan
  Balinese
  Bamum
  BassaVah
  Batak
  Bengali
  BeriaErfe
  Bhaiksuki
  Bopomofo
  Brahmi
  Braille
  Buginese
  Buhid
  CanadianAboriginal
  Carian
  CaucasianAlbanian
  Chakma
  Cham
  Cherokee
  Chorasmian
  Common
  Coptic
  Cuneiform
  Cypriot
  CyproMinoan
  Cyrillic
  Deseret
  Devanagari
  DivesAkuru
  Dogra
  Duployan
  EgyptianHieroglyphs
  Elbasan
  Elymaic
  Ethiopic
  Garay
  Georgian
  Glagolitic
  Gothic
  Grantha
  Greek
  Gujarati
  GunjalaGondi
  Gurmukhi
  GurungKhema
  Han
  Hangul
  HanifiRohingya
  Hanunoo
  Hatran
  Hebrew
  Hiragana
  ImperialAramaic
  Inherited
  InscriptionalPahlavi
  InscriptionalParthian
  Javanese
  Kaithi
  Kannada
  Katakana
  KatakanaOrHiragana
  Kawi
  KayahLi
  Kharoshthi
  KhitanSmallScript
  Khmer
  Khojki
  Khudawadi
  KiratRai
  Lao
  Latin
  Lepcha
  Limbu
  LinearA
  LinearB
  Lisu
  Lycian
  Lydian
  Mahajani
  Makasar
  Malayalam
  Mandaic
  Manichaean
  Marchen
  MasaramGondi
  Medefaidrin
  MeeteiMayek
  MendeKikakui
  MeroiticCursive
  MeroiticHieroglyphs
  Miao
  Modi
  Mongolian
  Mro
  Multani
  Myanmar
  Nabataean
  NagMundari
  Nandinagari
  NewTaiLue
  Newa
  Nko
  Nushu
  NyiakengPuachueHmong
  Ogham
  OlChiki
  OlOnal
  OldHungarian
  OldItalic
  OldNorthArabian
  OldPermic
  OldPersian
  OldSogdian
  OldSouthArabian
  OldTurkic
  OldUyghur
  Oriya
  Osage
  Osmanya
  PahawhHmong
  Palmyrene
  PauCinHau
  PhagsPa
  Phoenician
  PsalterPahlavi
  Rejang
  Runic
  Samaritan
  Saurashtra
  Sharada
  Shavian
  Siddham
  Sidetic
  SignWriting
  Sinhala
  Sogdian
  SoraSompeng
  Soyombo
  Sundanese
  Sunuwar
  SylotiNagri
  Syriac
  Tagalog
  Tagbanwa
  TaiLe
  TaiTham
  TaiViet
  TaiYo
  Takri
  Tamil
  Tangsa
  Tangut
  Telugu
  Thaana
  Thai
  Tibetan
  Tifinagh
  Tirhuta
  Todhri
  TolongSiki
  Toto
  TuluTigalari
  Ugaritic
  Unknown
  Vai
  Vithkuqi
  Wancho
  WarangCiti
  Yezidi
  Yi
  ZanabazarSquare
}

///|
pub extend Script with Eq::{equal, not_equal}

///|
pub extend Script with Show::{output, to_string}

///|
pub impl Show for Script with fn output(self, logger) {
  for i, s in scripts {
    if s == self {
      logger.write_string(script_name_lex.get(i))
      return
    }
  }
}

///|
/// The script of `ch`; unassigned and unknown code points are `Unknown`.
pub fn script(ch : Char) -> Script {
  scripts[script_trie.get_raw(ch.to_int())]
}

///|
/// The scripts `ch` can belong to: the ScriptExtensions.txt list when it has
/// one, and `[script(ch)]` when it does not.
pub fn extensions(ch : Char) -> Array[Script] {
  let id = ext_trie.get_raw(ch.to_int())
  if id == 0 {
    return [script(ch)]
  }
  let lo = @trie.u16_le(ext_offs, (id - 1) * 2)
  let hi = @trie.u16_le(ext_offs, id * 2)
  let out : Array[Script] = []
  for k in lo..<hi {
    out.push(scripts[ext_vals[k].to_int()])
  }
  out
}

///|
/// The ranges the script covers: closed intervals, ascending by their start,
/// neighbours joined.
pub fn Script::ranges(self : Script) -> Array[(Int32, Int32)] {
  let mut i = 0
  while scripts[i] != self {
    i += 1
  }
  @trie.decode_ranges(
    script_ranges_blob,
    @trie.u24_le(script_ranges_offs, i * 3),
    @trie.u24_le(script_ranges_offs, (i + 1) * 3),
  )
}

///|
/// The ranges where the script is one of the scripts a character is used
/// with: Script_Extensions where the database writes one, and the script the
/// character is listed under where it does not. A character shared between
/// scripts changes hands, so this is not `ranges` plus more: the prolonged
/// sound mark is Common on its own, and here it belongs to Hiragana and
/// Katakana instead.
pub fn Script::extended_ranges(self : Script) -> Array[(Int32, Int32)] {
  let mut i = 0
  while scripts[i] != self {
    i += 1
  }
  @trie.decode_ranges(
    scx_ranges_blob,
    @trie.u24_le(scx_ranges_offs, i * 3),
    @trie.u24_le(scx_ranges_offs, (i + 1) * 3),
  )
}

///|
/// The script called `name` — a long name ("Latin", "Old Italic") or a
/// four-letter code ("Latn", "Ital"), matched the loose way of UAX #44
/// (LM3): case, spaces, underscores, hyphens and a leading "is" are ignored.
pub fn Script::of(name : StringView) -> Script? {
  match find_key(name) {
    Some(i) => Some(scripts[loose_values[i].to_int()])
    None => None
  }
}

///|
fn loose_key(name : StringView) -> String {
  let out = StringBuilder()
  for ch in name {
    if ch != ' ' && ch != '\t' && ch != '_' && ch != '-' {
      out.write_char(ch.to_ascii_lowercase())
    }
  }
  let key = out.to_string()
  if key.has_prefix("is") {
    key[2:].to_owned()
  } else {
    key
  }
}

///|
fn find_key(name : StringView) -> Int32? {
  let key = loose_key(name)
  let n = loose_key_lex.length()
  let mut a : Int32 = 0
  let mut b = n
  while a < b {
    let mid = (a + b) / 2
    if compare_key(loose_key_lex.get(mid), key) < 0 {
      a = mid + 1
    } else {
      b = mid
    }
  }
  if a < n && compare_key(loose_key_lex.get(a), key) == 0 {
    Some(a)
  } else {
    None
  }
}

///|
fn compare_key(a : String, b : String) -> Int32 {
  let n = if a.length() < b.length() { a.length() } else { b.length() }
  for i in 0..<n {
    let x = a.unsafe_get(i)
    let y = b.unsafe_get(i)
    if x != y {
      return if x < y { -1 } else { 1 }
    }
  }
  if a.length() < b.length() {
    -1
  } else if a.length() > b.length() {
    1
  } else {
    0
  }
}

///|
pub extend Script with Debug::{to_repr}
