///|
/// Detect CVE-2021-42574 (Trojan Source) unclosed, unmatched, or cross-nested
/// bidirectional formatting controls (`LRE`, `RLE`, `LRO`, `RLO`, `PDF`, `LRI`,
/// `RLI`, `FSI`, `PDI`) on every line of `s`.
///
/// Returns ascending UTF-16 code-unit offsets of every offending control
/// character; an empty array means all directional scopes on every line are
/// cleanly balanced.
pub fn detect_bidi_trojan(s : StringView) -> Array[Int32] {
  let bad : Array[Int32] = []
  // Stack entries: (utf16_offset, is_isolate)
  let stack_off : Array[Int32] = []
  let stack_iso : Array[Bool] = []
  let mut off : Int32 = 0
  for ch in s {
    let cp = ch.to_int()
    if cp == 0x0A || cp == 0x0D || cp == 0x85 || cp == 0x2028 || cp == 0x2029 {
      // End of line: any unclosed embedding/override/isolate is a Trojan Source finding.
      for o in stack_off {
        bad.push(o)
      }
      stack_off.clear()
      stack_iso.clear()
    } else if cp == 0x202A || cp == 0x202B || cp == 0x202D || cp == 0x202E {
      // LRE, RLE, LRO, RLO
      stack_off.push(off)
      stack_iso.push(false)
    } else if cp == 0x2066 || cp == 0x2067 || cp == 0x2068 {
      // LRI, RLI, FSI
      stack_off.push(off)
      stack_iso.push(true)
    } else if cp == 0x202C {
      // PDF: must close an explicit embedding/override on top of stack.
      if stack_off.length() == 0 || stack_iso[stack_iso.length() - 1] {
        bad.push(off)
      } else {
        ignore(stack_off.pop())
        ignore(stack_iso.pop())
      }
    } else if cp == 0x2069 {
      // PDI: closes the innermost isolate; any unclosed embedding inside it is flagged.
      let mut found_iso = -1
      let mut k = stack_iso.length() - 1
      while k >= 0 {
        if stack_iso[k] {
          found_iso = k
          break
        }
        k -= 1
      }
      if found_iso < 0 {
        bad.push(off)
      } else {
        for j in (found_iso + 1)..<stack_off.length() {
          bad.push(stack_off[j])
        }
        while stack_off.length() > found_iso {
          ignore(stack_off.pop())
          ignore(stack_iso.pop())
        }
      }
    }
    off += ch.utf16_len()
  }
  for o in stack_off {
    bad.push(o)
  }
  bad.sort()
  bad
}
