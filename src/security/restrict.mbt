///|
pub using @moonucd {type RestrictionLevel}

///|
/// UTS #39 `Identifier_Status` (`IdentifierStatus.txt`).
#derive(Eq, Compare, Hash, Debug, ToJson, FromJson)
pub(all) enum IdentifierStatus {
  Allowed
  Restricted
}

///|
pub impl Show for IdentifierStatus with fn output(self, logger) {
  match self {
    Allowed => logger.write_string("Allowed")
    Restricted => logger.write_string("Restricted")
  }
}

///|
/// UTS #39 `Identifier_Type` (`IdentifierType.txt`).
#derive(Eq, Compare, Hash, Debug, ToJson, FromJson)
pub(all) enum IdentifierType {
  NotCharacter
  Deprecated
  DefaultIgnorable
  NotNfkc
  NotXid
  Exclusion
  Obsolete
  Technical
  UncommonUse
  LimitedUse
  Inclusion
  Recommended
}

///|
pub impl Show for IdentifierType with fn output(self, logger) {
  match self {
    NotCharacter => logger.write_string("Not_Character")
    Deprecated => logger.write_string("Deprecated")
    DefaultIgnorable => logger.write_string("Default_Ignorable")
    NotNfkc => logger.write_string("Not_NFKC")
    NotXid => logger.write_string("Not_XID")
    Exclusion => logger.write_string("Exclusion")
    Obsolete => logger.write_string("Obsolete")
    Technical => logger.write_string("Technical")
    UncommonUse => logger.write_string("Uncommon_Use")
    LimitedUse => logger.write_string("Limited_Use")
    Inclusion => logger.write_string("Inclusion")
    Recommended => logger.write_string("Recommended")
  }
}

///|
let id_types : FixedArray[IdentifierType] = [
  NotCharacter,
  Deprecated,
  DefaultIgnorable,
  NotNfkc,
  NotXid,
  Exclusion,
  Obsolete,
  Technical,
  UncommonUse,
  LimitedUse,
  Inclusion,
  Recommended,
]

///|
fn mask_of(ch : Char) -> Int32 {
  let id = sec_trie.get_raw(ch.to_int())
  @trie.u16_le(sec_masks, id * 2)
}

///|
/// UTS #39 `Identifier_Status` of `ch`.
pub fn identifier_status(ch : Char) -> IdentifierStatus {
  if ((mask_of(ch) >> 12) & 1) != 0 {
    Allowed
  } else {
    Restricted
  }
}

///|
/// UTS #39 `Identifier_Type` values of `ch` (a character may carry multiple
/// restriction reasons).
pub fn identifier_type(ch : Char) -> Array[IdentifierType] {
  let m = mask_of(ch) & 0x0FFF
  let out : Array[IdentifierType] = []
  for i in 0..<12 {
    if ((m >> i) & 1) != 0 {
      out.push(id_types[i])
    }
  }
  out
}

///|
fn is_common_or_inherited(s : @script.Script) -> Bool {
  s == @script.Common || s == @script.Inherited
}

///|
fn filter_real_scripts(exts : Array[@script.Script]) -> Array[@script.Script] {
  let out : Array[@script.Script] = []
  for sc in exts {
    if !is_common_or_inherited(sc) {
      out.push(sc)
    }
  }
  out
}

///|
/// Compute the UTS #39 §5.1 augmented script sets of `s` (each character's
/// non-Common/Inherited `Script_Extensions` set) and return whether they have a
/// non-empty intersection (i.e. single-script / free of mixed scripts).
pub fn check_mixed_script(s : StringView) -> Bool {
  let mut resolved : Array[@script.Script]? = None
  for ch in s {
    let real = filter_real_scripts(@script.extensions(ch))
    if real.length() == 0 {
      continue
    }
    match resolved {
      None => resolved = Some(real)
      Some(prev) => {
        let next : Array[@script.Script] = []
        for sc in prev {
          if real.contains(sc) {
            next.push(sc)
          }
        }
        if next.length() == 0 {
          return false
        }
        resolved = Some(next)
      }
    }
  }
  true
}

///|
fn script_set_of(s : StringView) -> Array[@script.Script] {
  // Collect distinct non-Common/Inherited primary scripts (using augmented
  // resolution so shared characters like U+30FC do not create false mixes).
  let sets : Array[Array[@script.Script]] = []
  for ch in s {
    let real = filter_real_scripts(@script.extensions(ch))
    if real.length() > 0 {
      sets.push(real)
    }
  }
  let chosen : Array[@script.Script] = []
  // Prefer single-element script sets first so shared chars align with them.
  for st in sets {
    if st.length() == 1 && !chosen.contains(st[0]) {
      chosen.push(st[0])
    }
  }
  for st in sets {
    let mut covered = false
    for sc in st {
      if chosen.contains(sc) {
        covered = true
        break
      }
    }
    if !covered {
      chosen.push(st[0])
    }
  }
  chosen
}

///|
fn all_allowed(s : StringView, allow_unassigned : Bool) -> Bool {
  for ch in s {
    if identifier_status(ch) is Restricted {
      if allow_unassigned && @moonucd.category(ch) is Cn {
        continue
      }
      return false
    }
  }
  true
}

///|
fn is_highly_restrictive_scripts(scripts : Array[@script.Script]) -> Bool {
  // Allowed combos per UTS #39 §5.2:
  // Latin + Han + Hiragana + Katakana; Latin + Han + Bopomofo; Latin + Han + Hangul
  let mut jp = true
  let mut cn = true
  let mut kr = true
  for sc in scripts {
    if sc != @script.Latin &&
      sc != @script.Han &&
      sc != @script.Hiragana &&
      sc != @script.Katakana {
      jp = false
    }
    if sc != @script.Latin && sc != @script.Han && sc != @script.Bopomofo {
      cn = false
    }
    if sc != @script.Latin && sc != @script.Han && sc != @script.Hangul {
      kr = false
    }
  }
  jp || cn || kr
}

///|
fn is_moderately_restrictive_scripts(scripts : Array[@script.Script]) -> Bool {
  if is_highly_restrictive_scripts(scripts) {
    return true
  }
  // Latin + one other recommended script (excluding Cyrillic, Greek, Cherokee).
  if scripts.length() != 2 || !scripts.contains(@script.Latin) {
    return false
  }
  for sc in scripts {
    if sc == @script.Latin {
      continue
    }
    if sc == @script.Cyrillic || sc == @script.Greek || sc == @script.Cherokee {
      return false
    }
    return true
  }
  false
}

///|
/// Check whether `s` satisfies the UTS #39 §5.2 `RestrictionLevel` (default
/// `ModeratelyRestrictive`).
pub fn check_restriction(
  s : StringView,
  level~ : RestrictionLevel = ModeratelyRestrictive,
) -> Bool {
  check_restriction_inner(s, level, false)
}

///|
fn check_restriction_inner(
  s : StringView,
  level : RestrictionLevel,
  allow_unassigned : Bool,
) -> Bool {
  match level {
    Unrestricted => true
    AsciiOnly => {
      for ch in s {
        if ch.to_int() >= 0x80 {
          return false
        }
      }
      true
    }
    MinimallyRestrictive => all_allowed(s, allow_unassigned)
    SingleScript => all_allowed(s, allow_unassigned) && check_mixed_script(s)
    HighlyRestrictive => {
      if !all_allowed(s, allow_unassigned) {
        return false
      }
      if check_mixed_script(s) {
        return true
      }
      is_highly_restrictive_scripts(script_set_of(s))
    }
    ModeratelyRestrictive => {
      if !all_allowed(s, allow_unassigned) {
        return false
      }
      if check_mixed_script(s) {
        return true
      }
      is_moderately_restrictive_scripts(script_set_of(s))
    }
  }
}

///|
/// Combined UTS #39 security gate configured through `@moonknob.Merge`
/// (`@moonucd.SecurityConfig`): checks restriction level and optional
/// CVE-2021-42574 BiDi Trojan Source controls.
#callsite(autofill(loc))
pub fn check_security(
  s : StringView,
  config~ : @moonucd.SecurityConfig = @moonucd.security_config,
  level? : RestrictionLevel,
  allow_unassigned? : Bool,
  check_trojan? : Bool,
  wins~ : @moonknob.Wins = Extra,
  clash~ : @moonknob.OnClash[@moonucd.SecurityConfig] = Ignore,
  loc~ : SourceLoc,
) -> Bool {
  let cfg = @moonucd.resolve_security_config(
    config~,
    level?,
    allow_unassigned?,
    check_trojan?,
    wins~,
    clash~,
    loc~,
  )
  if cfg.check_trojan && detect_bidi_trojan(s).length() > 0 {
    return false
  }
  check_restriction_inner(s, cfg.level, cfg.allow_unassigned)
}
