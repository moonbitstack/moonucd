///|
/// Paragraph base direction for UAX #9 analysis.
#derive(Eq, Compare, Hash, Debug, ToJson, FromJson)
pub(all) enum ParagraphDirection {
  AutoLtr
  AutoRtl
  Ltr
  Rtl
}

///|
pub impl Show for ParagraphDirection with fn output(self, logger) {
  match self {
    AutoLtr => logger.write_string("AutoLtr")
    AutoRtl => logger.write_string("AutoRtl")
    Ltr => logger.write_string("Ltr")
    Rtl => logger.write_string("Rtl")
  }
}

///|
let bc_l : Int32 = 0

///|
let bc_r : Int32 = 1

///|
let bc_al : Int32 = 2

///|
let bc_en : Int32 = 3

///|
let bc_es : Int32 = 4

///|
let bc_et : Int32 = 5

///|
let bc_an : Int32 = 6

///|
let bc_cs : Int32 = 7

///|
let bc_nsm : Int32 = 8

///|
let bc_bn : Int32 = 9

///|
let bc_b : Int32 = 10

///|
let bc_s : Int32 = 11

///|
let bc_ws : Int32 = 12

///|
let bc_on : Int32 = 13

///|
let bc_lre : Int32 = 14

///|
let bc_lro : Int32 = 15

///|
let bc_rle : Int32 = 16

///|
let bc_rlo : Int32 = 17

///|
let bc_pdf : Int32 = 18

///|
let bc_lri : Int32 = 19

///|
let bc_rli : Int32 = 20

///|
let bc_fsi : Int32 = 21

///|
let bc_pdi : Int32 = 22

///|
fn bidi_code(b : @moonucd.Bidi) -> Int32 {
  match b {
    L => bc_l
    R => bc_r
    AL => bc_al
    EN => bc_en
    ES => bc_es
    ET => bc_et
    AN => bc_an
    CS => bc_cs
    NSM => bc_nsm
    BN => bc_bn
    B => bc_b
    S => bc_s
    WS => bc_ws
    ON => bc_on
    LRE => bc_lre
    LRO => bc_lro
    RLE => bc_rle
    RLO => bc_rlo
    PDF => bc_pdf
    LRI => bc_lri
    RLI => bc_rli
    FSI => bc_fsi
    PDI => bc_pdi
  }
}

///|
fn is_x9_removed(c : Int32) -> Bool {
  c == bc_rle ||
  c == bc_lre ||
  c == bc_rlo ||
  c == bc_lro ||
  c == bc_pdf ||
  c == bc_bn
}

///|
fn is_iso_init(c : Int32) -> Bool {
  c == bc_lri || c == bc_rli || c == bc_fsi
}

///|
fn is_ni(c : Int32) -> Bool {
  c == bc_b ||
  c == bc_s ||
  c == bc_ws ||
  c == bc_on ||
  c == bc_fsi ||
  c == bc_lri ||
  c == bc_rli ||
  c == bc_pdi
}

///|
fn dir_of(level : Int32) -> Int32 {
  if level % 2 == 1 {
    bc_r
  } else {
    bc_l
  }
}

///|
/// UAX #9 P2–P3: determine paragraph (or FSI) level from first strong L/R/AL
/// outside nested isolate pairs. `stop_on_pdi` is `true` only for X5c (`FSI`).
fn find_first_strong(
  orig : Array[Int32],
  start : Int32,
  end : Int32,
  fallback : Int32,
  stop_on_pdi : Bool,
) -> Int32 {
  let mut depth : Int32 = 0
  for i in start..<end {
    let c = orig[i]
    if is_iso_init(c) {
      depth += 1
    } else if c == bc_pdi {
      if depth > 0 {
        depth -= 1
      } else if stop_on_pdi {
        return fallback
      }
    } else if depth == 0 {
      if c == bc_l {
        return 0
      }
      if c == bc_r || c == bc_al {
        return 1
      }
    }
  }
  fallback
}

///|
/// Complete UAX #9 analysis result for a text paragraph.
struct BidiInfo {
  cps : Array[Int32]
  char_offsets : Array[Int32]
  orig : Array[Int32]
  para_level : Int32
  resolved_levels : Array[Int32]
}

///|
/// Analyze `text` with UAX #9 (P1–P3, X1–X10, W1–W7, N0–N2, I1–I2).
pub fn BidiInfo::analyze(
  text : StringView,
  dir~ : ParagraphDirection = AutoLtr,
) -> BidiInfo {
  let cps : Array[Int32] = []
  let char_offsets : Array[Int32] = []
  let orig : Array[Int32] = []
  let mut off : Int32 = 0
  for ch in text {
    cps.push(ch.to_int())
    char_offsets.push(off)
    off += ch.utf16_len()
    orig.push(bidi_code(@moonucd.bidi(ch)))
  }
  char_offsets.push(off)
  let (para_level, resolved_levels) = run_uba(cps, orig, dir)
  { cps, char_offsets, orig, para_level, resolved_levels, }
}

///|
/// Resolved paragraph base embedding level (`0` = LTR, `1` = RTL).
pub fn BidiInfo::paragraph_level(self : BidiInfo) -> Int32 {
  self.para_level
}

///|
/// Resolved UAX #9 embedding level for each code point (`0..125`, or `-1` for
/// X9-removed explicit formatting characters before L1).
pub fn BidiInfo::levels(self : BidiInfo) -> Array[Int32] {
  self.resolved_levels.copy()
}

///|
/// Analyze raw `Bidi` class sequences directly (for UAX #9 `BidiTest.txt`
/// conformance and programmatic class-level callers).
pub fn analyze_classes(
  classes : Array[@moonucd.Bidi],
  dir~ : ParagraphDirection = AutoLtr,
) -> (Int32, Array[Int32], Array[Int32]) {
  let n = classes.length()
  let cps = Array::make(n, -1)
  let orig : Array[Int32] = []
  for b in classes {
    orig.push(bidi_code(b))
  }
  let (para_level, levels) = run_uba(cps, orig, dir)
  let l1_levels = apply_l1(orig, levels, para_level, 0, n)
  let order = visual_order(orig, l1_levels, 0, n)
  (para_level, l1_levels, order)
}

///|
fn run_uba(
  cps : Array[Int32],
  orig : Array[Int32],
  dir : ParagraphDirection,
) -> (Int32, Array[Int32]) {
  let n = orig.length()
  let para_level = match dir {
    Ltr => 0
    Rtl => 1
    AutoLtr => find_first_strong(orig, 0, n, 0, false)
    AutoRtl => find_first_strong(orig, 0, n, 1, false)
  }
  let types = orig.copy()
  let levels = Array::make(n, para_level)
  let st_lvl : Array[Int32] = [para_level]
  let st_ovr : Array[Int32] = [0]
  let st_iso : Array[Bool] = [false]
  let mut over_iso : Int32 = 0
  let mut over_emb : Int32 = 0
  let mut valid_iso : Int32 = 0
  for i in 0..<n {
    let c = orig[i]
    let top_lvl = st_lvl[st_lvl.length() - 1]
    let top_ovr = st_ovr[st_ovr.length() - 1]
    if c == bc_rle || c == bc_lre || c == bc_rlo || c == bc_lro {
      let next_lvl = if c == bc_rle || c == bc_rlo {
        (top_lvl + 1) | 1
      } else {
        (top_lvl + 2) & -2
      }
      let next_ovr = if c == bc_lro { 1 } else if c == bc_rlo { 2 } else { 0 }
      if next_lvl <= 125 && over_iso == 0 && over_emb == 0 {
        st_lvl.push(next_lvl)
        st_ovr.push(next_ovr)
        st_iso.push(false)
      } else if over_iso == 0 {
        over_emb += 1
      }
      levels[i] = -1
    } else if c == bc_rli || c == bc_lri || c == bc_fsi {
      levels[i] = top_lvl
      if top_ovr == 1 {
        types[i] = bc_l
      } else if top_ovr == 2 {
        types[i] = bc_r
      }
      let rtl_iso = if c == bc_rli {
        true
      } else if c == bc_lri {
        false
      } else {
        find_first_strong(orig, i + 1, n, 0, true) == 1
      }
      let next_lvl = if rtl_iso {
        (top_lvl + 1) | 1
      } else {
        (top_lvl + 2) & -2
      }
      if next_lvl <= 125 && over_iso == 0 && over_emb == 0 {
        valid_iso += 1
        st_lvl.push(next_lvl)
        st_ovr.push(0)
        st_iso.push(true)
      } else {
        over_iso += 1
      }
    } else if c == bc_pdi {
      if over_iso > 0 {
        over_iso -= 1
      } else if valid_iso > 0 {
        over_emb = 0
        while st_iso.length() > 1 && !st_iso[st_iso.length() - 1] {
          ignore(st_lvl.pop())
          ignore(st_ovr.pop())
          ignore(st_iso.pop())
        }
        if st_iso.length() > 1 {
          ignore(st_lvl.pop())
          ignore(st_ovr.pop())
          ignore(st_iso.pop())
        }
        valid_iso -= 1
      }
      let cur_lvl = st_lvl[st_lvl.length() - 1]
      let cur_ovr = st_ovr[st_ovr.length() - 1]
      levels[i] = cur_lvl
      if cur_ovr == 1 {
        types[i] = bc_l
      } else if cur_ovr == 2 {
        types[i] = bc_r
      }
    } else if c == bc_pdf {
      if over_iso == 0 {
        if over_emb > 0 {
          over_emb -= 1
        } else if !st_iso[st_iso.length() - 1] && st_lvl.length() >= 2 {
          ignore(st_lvl.pop())
          ignore(st_ovr.pop())
          ignore(st_iso.pop())
        }
      }
      levels[i] = -1
    } else if c == bc_bn {
      levels[i] = -1
    } else if c == bc_b {
      levels[i] = para_level
    } else {
      levels[i] = top_lvl
      if top_ovr == 1 {
        types[i] = bc_l
      } else if top_ovr == 2 {
        types[i] = bc_r
      }
    }
  }
  resolve_sequences(cps, orig, types, levels, para_level)
  (para_level, levels)
}
