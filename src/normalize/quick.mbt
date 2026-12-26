///|
/// Tri-state UAX #15 Quick_Check verdict: `Yes` guarantees the input is
/// already normalized (zero allocation), `No` guarantees it is not, and
/// `Maybe` requires full decomposition/recomposition to decide.
#derive(Eq, Compare, Hash, Debug, ToJson, FromJson)
pub(all) enum QuickCheck {
  Yes
  No
  Maybe
}

///|
pub impl Show for QuickCheck with fn output(self, logger) {
  match self {
    Yes => logger.write_string("Yes")
    No => logger.write_string("No")
    Maybe => logger.write_string("Maybe")
  }
}

///|
fn qc_code(form : Form, cp : Int32) -> Int32 {
  let packed = qc_trie.get_raw(cp)
  let shift = match form {
    NFC => 0
    NFD => 2
    NFKC => 4
    NFKD => 6
  }
  (packed >> shift) & 3
}

///|
/// UAX #15 §9.1 Quick_Check scan over `s` for `form`. Pure ASCII short-circuits
/// directly to `Yes` with zero table lookups.
pub fn quick_check(form : Form, s : StringView) -> QuickCheck {
  let mut last_ccc : Int32 = 0
  let mut res : QuickCheck = Yes
  for ch in s {
    let cp = ch.to_int()
    if cp < 0x80 {
      last_ccc = 0
      continue
    }
    let ccc = ccc_of(cp)
    if ccc != 0 && last_ccc > ccc {
      return No
    }
    let q = qc_code(form, cp)
    if q == 1 {
      return No
    }
    if q == 2 {
      res = Maybe
    }
    last_ccc = ccc
  }
  res
}

///|
/// True when `s` is already in `form` (no change under `normalize`).
pub fn is_normalized(form : Form, s : StringView) -> Bool {
  match quick_check(form, s) {
    Yes => true
    No => false
    Maybe => normalize(form, s) == s.to_owned()
  }
}
