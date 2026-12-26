///|
/// UTS #10 §8 collation-aware substring search: finds the first extended
/// grapheme-cluster-aligned span `(start, end)` (in UTF-16 code units) inside
/// `haystack` whose UCA sort key equals `needle`'s sort key under the given
/// strength and options (e.g. `strength=Primary` for accent- and
/// case-insensitive search such as finding `"cafe"` in `"Hello Café"`).
#callsite(autofill(loc))
pub fn uca_find(
  haystack : StringView,
  needle : StringView,
  config~ : @moonucd.CollateConfig = @moonucd.collate_config,
  strength? : CollateStrength,
  alternate? : AlternateHandling,
  numeric? : Bool,
  backwards? : Bool,
  tailoring? : &Tailoring,
  wins~ : @moonknob.Wins = Extra,
  clash~ : @moonknob.OnClash[@moonucd.CollateConfig] = Ignore,
  loc~ : SourceLoc,
) -> (Int32, Int32)? {
  let cfg = @moonucd.resolve_collate_config(
    config~,
    strength?,
    alternate?,
    numeric?,
    backwards?,
    wins~,
    clash~,
    loc~,
  )
  if needle.length() == 0 {
    return Some((0, 0))
  }
  let target = build_sort_key(needle, cfg, tailoring)
  let bounds : Array[Int32] = [0]
  let mut off : Int32 = 0
  for g in @segment.graphemes_iter(haystack) {
    off += g.length()
    bounds.push(off)
  }
  let m = bounds.length() - 1
  for i in 0..<m {
    for j in (i + 1)..<=m {
      let sub = haystack.exact_view(start=bounds[i], end=bounds[j])
      let key = build_sort_key(sub, cfg, tailoring)
      if key == target {
        return Some((bounds[i], bounds[j]))
      }
      // If `sub` already has a strictly longer non-zero primary prefix than
      // `target` (when not shifted), extending `j` cannot shorten it.
      if !(cfg.alternate is Shifted) && key.length() > target.length() + 4 {
        break
      }
    }
  }
  None
}
