///|
let lb_ak : Int32 = 2

///|
let lb_al : Int32 = 3

///|
let lb_ap : Int32 = 4

///|
let lb_as_ : Int32 = 5

///|
let lb_b2 : Int32 = 6

///|
let lb_ba : Int32 = 7

///|
let lb_bb : Int32 = 8

///|
let lb_bk : Int32 = 9

///|
let lb_cb : Int32 = 10

///|
let lb_cj : Int32 = 11

///|
let lb_cl : Int32 = 12

///|
let lb_cm : Int32 = 13

///|
let lb_cp : Int32 = 14

///|
let lb_cr : Int32 = 15

///|
let lb_eb : Int32 = 16

///|
let lb_em : Int32 = 17

///|
let lb_ex : Int32 = 18

///|
let lb_gl : Int32 = 19

///|
let lb_h2 : Int32 = 20

///|
let lb_h3 : Int32 = 21

///|
let lb_hh : Int32 = 22

///|
let lb_hl : Int32 = 23

///|
let lb_hy : Int32 = 24

///|
let lb_id : Int32 = 25

///|
let lb_in_ : Int32 = 26

///|
let lb_is : Int32 = 27

///|
let lb_jl : Int32 = 28

///|
let lb_jt : Int32 = 29

///|
let lb_jv : Int32 = 30

///|
let lb_lf : Int32 = 31

///|
let lb_nl : Int32 = 32

///|
let lb_ns : Int32 = 33

///|
let lb_nu : Int32 = 34

///|
let lb_op : Int32 = 35

///|
let lb_po : Int32 = 36

///|
let lb_pr : Int32 = 37

///|
let lb_qu : Int32 = 38

///|
let lb_ri : Int32 = 39

///|
let lb_sp : Int32 = 42

///|
let lb_sy : Int32 = 43

///|
let lb_vf : Int32 = 44

///|
let lb_vi : Int32 = 45

///|
let lb_wj : Int32 = 46

///|
let lb_zw : Int32 = 47

///|
let lb_zwj : Int32 = 48

///|
let eaw_a : Int32 = 1

///|
let eaw_f : Int32 = 2

///|
let eaw_h : Int32 = 3

///|
let eaw_w : Int32 = 6

///|
let gc_pi : Int32 = 3

///|
let gc_pf : Int32 = 4

///|
let gc_cn : Int32 = 5

///|
let gc_unassigned : Int32 = 7

///|
let dotted_circle : Int32 = 0x25CC

///|
fn is_loose_breakable(cp : Int32) -> Bool {
  // CSS Text Level 4 Loose: hyphens/dashes, inseparable ellipses, CJK iteration marks, small kana (CJ).
  is_orig_cj(cp) ||
  cp == 0x2010 ||
  cp == 0x2013 ||
  cp == 0x2025 ||
  cp == 0x2026 ||
  cp == 0x3005 ||
  cp == 0x301C ||
  cp == 0x303B ||
  cp == 0x309D ||
  cp == 0x309E ||
  cp == 0x30A0 ||
  cp == 0x30FD ||
  cp == 0x30FE
}

///|
/// Apply CSS Text Level 4 `LineBreakConfig` class tailoring (`Loose` maps
/// conditional Japanese starters `CJ` and relaxed punctuation to `ID`, while
/// `Strict` keeps `CJ` as `NS`).
fn apply_style_class(
  cp : Int32,
  cls : Int32,
  cfg : @moonucd.LineBreakConfig,
) -> Int32 {
  match cfg.style {
    Loose if is_loose_breakable(cp) => lb_id
    Normal if is_orig_cj(cp) && cp == 0x30FC => lb_ns
    Strict if is_orig_cj(cp) => lb_ns
    _ => cls
  }
}

///|
fn is_cjk_or_hangul_class(cls : Int32) -> Bool {
  cls == lb_id ||
  cls == lb_cj ||
  cls == lb_h2 ||
  cls == lb_h3 ||
  cls == lb_jl ||
  cls == lb_jv ||
  cls == lb_jt
}

///|
fn apply_style_break(
  lcls : Int32,
  rcls : Int32,
  base : Bool,
  cfg : @moonucd.LineBreakConfig,
) -> Bool {
  if cfg.keep_all &&
    is_cjk_or_hangul_class(lcls) &&
    is_cjk_or_hangul_class(rcls) {
    return false
  }
  if cfg.break_all &&
    (lcls == lb_al || lcls == lb_hl || lcls == lb_nu) &&
    (rcls == lb_al || rcls == lb_hl || rcls == lb_nu) {
    return true
  }
  base
}

///|
fn is_ea_char(cls : Int32, cp : Int32) -> Bool {
  if cls == lb_id || cls == lb_eb || cls == lb_em || cls == lb_cj {
    true
  } else {
    let e = eaw_lookup(cp)
    e == eaw_a || e == eaw_f || e == eaw_h || e == eaw_w
  }
}

///|
fn is_ako(cls : Int32, cp : Int32) -> Bool {
  cls == lb_ak || cls == lb_as_ || cp == dotted_circle
}

///|
fn ea_wide(cp : Int32) -> Bool {
  let e = eaw_lookup(cp)
  e == eaw_w || e == eaw_f
}

///|
fn back_skip_sp(tokens : Array[LbToken], start : Int32) -> Int32 {
  let mut j = start - 1
  while j >= 0 && tokens[j].cls == lb_sp {
    j -= 1
  }
  j
}

///|
fn before_quote(c : Int32) -> Bool {
  c == lb_bk ||
  c == lb_cr ||
  c == lb_lf ||
  c == lb_nl ||
  c == lb_op ||
  c == lb_qu ||
  c == lb_gl ||
  c == lb_sp ||
  c == lb_zw
}

///|
fn after_close(c : Int32) -> Bool {
  c == lb_sp ||
  c == lb_gl ||
  c == lb_wj ||
  c == lb_cl ||
  c == lb_qu ||
  c == lb_cp ||
  c == lb_ex ||
  c == lb_is ||
  c == lb_sy ||
  c == lb_bk ||
  c == lb_cr ||
  c == lb_lf ||
  c == lb_nl ||
  c == lb_zw
}

///|
fn ctx_before(c : Int32) -> Bool {
  c == lb_bk ||
  c == lb_cr ||
  c == lb_lf ||
  c == lb_nl ||
  c == lb_sp ||
  c == lb_zw ||
  c == lb_cb ||
  c == lb_gl
}

///|
fn is_nu_sy_is(c : Int32) -> Bool {
  c == lb_nu || c == lb_sy || c == lb_is
}

///|
fn num_ctx(tokens : Array[LbToken], k : Int32) -> Int32 {
  let mut j = k - 1
  while j >= 0 && tokens[j].cls == lb_sp {
    j -= 1
  }
  if j < 0 {
    return 0
  }
  let end = tokens[j].cls
  if end == lb_cl || end == lb_cp {
    let mut p = j - 1
    while p >= 0 && tokens[p].cls == lb_sp {
      p -= 1
    }
    if p < 0 || !is_nu_sy_is(tokens[p].cls) {
      return 0
    }
    let mut q = p
    while q - 1 >= 0 && is_nu_sy_is(tokens[q - 1].cls) {
      q -= 1
    }
    if end == lb_cl && tokens[q].cls == lb_nu {
      return 2
    } else if tokens[q].cls == lb_nu {
      return 3
    } else {
      return 0
    }
  }
  if end == lb_nu {
    return 1
  }
  if end == lb_sy || end == lb_is {
    let mut q = j
    while q - 1 >= 0 && is_nu_sy_is(tokens[q - 1].cls) {
      q -= 1
    }
    if tokens[q].cls == lb_nu {
      return 1
    }
    return 0
  }
  0
}

///|
fn op_followed_by_nu(tokens : Array[LbToken], k : Int32) -> Bool {
  if k >= tokens.length() || tokens[k].cls != lb_op {
    false
  } else {
    let mut m = k + 1
    while m < tokens.length() && tokens[m].cls == lb_sp {
      m += 1
    }
    m < tokens.length() && tokens[m].cls == lb_nu
  }
}

///|
fn op_followed_by_is_nu(tokens : Array[LbToken], k : Int32) -> Bool {
  if k >= tokens.length() || tokens[k].cls != lb_op {
    false
  } else {
    let mut m = k + 1
    while m < tokens.length() && tokens[m].cls == lb_sp {
      m += 1
    }
    if m >= tokens.length() || tokens[m].cls != lb_is {
      false
    } else {
      m += 1
      while m < tokens.length() && tokens[m].cls == lb_sp {
        m += 1
      }
      m < tokens.length() && tokens[m].cls == lb_nu
    }
  }
}
