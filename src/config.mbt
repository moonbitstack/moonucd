///|
/// CSS Text Level 4 line-breaking strictness style.
#derive(Eq, Compare, Hash, Debug, ToJson, FromJson)
pub(all) enum LineBreakStyle {
  Strict
  Normal
  Loose
}

///|
pub impl Show for LineBreakStyle with fn output(self, logger) {
  match self {
    Strict => logger.write_string("Strict")
    Normal => logger.write_string("Normal")
    Loose => logger.write_string("Loose")
  }
}

///|
/// UTS #10 collation comparison strength.
#derive(Eq, Compare, Hash, Debug, ToJson, FromJson)
pub(all) enum CollateStrength {
  Primary
  Secondary
  Tertiary
  Quaternary
  Identical
}

///|
pub impl Show for CollateStrength with fn output(self, logger) {
  match self {
    Primary => logger.write_string("Primary")
    Secondary => logger.write_string("Secondary")
    Tertiary => logger.write_string("Tertiary")
    Quaternary => logger.write_string("Quaternary")
    Identical => logger.write_string("Identical")
  }
}

///|
/// UTS #10 variable-weight element handling.
#derive(Eq, Compare, Hash, Debug, ToJson, FromJson)
pub(all) enum AlternateHandling {
  NonIgnorable
  Shifted
}

///|
pub impl Show for AlternateHandling with fn output(self, logger) {
  match self {
    NonIgnorable => logger.write_string("NonIgnorable")
    Shifted => logger.write_string("Shifted")
  }
}

///|
/// UTS #39 §5.2 identifier restriction levels.
#derive(Eq, Compare, Hash, Debug, ToJson, FromJson)
pub(all) enum RestrictionLevel {
  AsciiOnly
  SingleScript
  HighlyRestrictive
  ModeratelyRestrictive
  MinimallyRestrictive
  Unrestricted
}

///|
pub impl Show for RestrictionLevel with fn output(self, logger) {
  match self {
    AsciiOnly => logger.write_string("AsciiOnly")
    SingleScript => logger.write_string("SingleScript")
    HighlyRestrictive => logger.write_string("HighlyRestrictive")
    ModeratelyRestrictive => logger.write_string("ModeratelyRestrictive")
    MinimallyRestrictive => logger.write_string("MinimallyRestrictive")
    Unrestricted => logger.write_string("Unrestricted")
  }
}

///|
/// Configuration record for terminal cell width measurement.
#derive(Eq, Debug)
pub(all) struct WidthConfig {
  ambiguous : Int32
  strip_ansi : Bool
  tab_width : Int32
}

///|
/// Library preset for `WidthConfig`: East Asian Ambiguous width 1, ANSI intact,
/// 8-cell tab stops.
pub let width_config : WidthConfig = {
  ambiguous: 1,
  strip_ansi: false,
  tab_width: 8,
}

///|
/// Resolve a `WidthConfig` through `@moonknob.Merge` (`Preset < Config < Flat`).
#callsite(autofill(loc))
pub fn resolve_width_config(
  config~ : WidthConfig = width_config,
  ambiguous? : Int32,
  strip_ansi? : Bool,
  tab_width? : Int32,
  wins~ : @moonknob.Wins = Extra,
  clash~ : @moonknob.OnClash[WidthConfig] = Ignore,
  loc~ : SourceLoc,
) -> WidthConfig {
  let m = @moonknob.Merge::new(wins)
  let merged : WidthConfig = {
    ambiguous: m.pick("ambiguous", config.ambiguous, ambiguous),
    strip_ansi: m.pick("strip_ansi", config.strip_ansi, strip_ansi),
    tab_width: m.pick("tab_width", config.tab_width, tab_width),
  }
  m.settle(clash, config, merged, "moonucd: width_config and arguments", loc~)
}

///|
/// Configuration record for UAX #14 line breaking with CSS Text Level 4 style.
#derive(Eq, Debug)
pub(all) struct LineBreakConfig {
  style : LineBreakStyle
  break_all : Bool
  keep_all : Bool
}

///|
/// Library preset for `LineBreakConfig`: standard UAX #14 `Normal` style.
pub let linebreak_config : LineBreakConfig = {
  style: Normal,
  break_all: false,
  keep_all: false,
}

///|
/// Resolve a `LineBreakConfig` through `@moonknob.Merge` (`Preset < Config < Flat`).
#callsite(autofill(loc))
pub fn resolve_linebreak_config(
  config~ : LineBreakConfig = linebreak_config,
  style? : LineBreakStyle,
  break_all? : Bool,
  keep_all? : Bool,
  wins~ : @moonknob.Wins = Extra,
  clash~ : @moonknob.OnClash[LineBreakConfig] = Ignore,
  loc~ : SourceLoc,
) -> LineBreakConfig {
  let m = @moonknob.Merge::new(wins)
  let merged : LineBreakConfig = {
    style: m.pick("style", config.style, style),
    break_all: m.pick("break_all", config.break_all, break_all),
    keep_all: m.pick("keep_all", config.keep_all, keep_all),
  }
  m.settle(
    clash,
    config,
    merged,
    "moonucd: linebreak_config and arguments",
    loc~,
  )
}

///|
/// Configuration record for UTS #10 Unicode Collation Algorithm.
#derive(Eq, Debug)
pub(all) struct CollateConfig {
  strength : CollateStrength
  alternate : AlternateHandling
  numeric : Bool
  backwards : Bool
}

///|
/// Library preset for `CollateConfig`: tertiary strength, non-ignorable
/// variable weights, lexical digits, forward secondary weights.
pub let collate_config : CollateConfig = {
  strength: Tertiary,
  alternate: NonIgnorable,
  numeric: false,
  backwards: false,
}

///|
/// Resolve a `CollateConfig` through `@moonknob.Merge` (`Preset < Config < Flat`).
#callsite(autofill(loc))
pub fn resolve_collate_config(
  config~ : CollateConfig = collate_config,
  strength? : CollateStrength,
  alternate? : AlternateHandling,
  numeric? : Bool,
  backwards? : Bool,
  wins~ : @moonknob.Wins = Extra,
  clash~ : @moonknob.OnClash[CollateConfig] = Ignore,
  loc~ : SourceLoc,
) -> CollateConfig {
  let m = @moonknob.Merge::new(wins)
  let merged : CollateConfig = {
    strength: m.pick("strength", config.strength, strength),
    alternate: m.pick("alternate", config.alternate, alternate),
    numeric: m.pick("numeric", config.numeric, numeric),
    backwards: m.pick("backwards", config.backwards, backwards),
  }
  m.settle(clash, config, merged, "moonucd: collate_config and arguments", loc~)
}

///|
/// Configuration record for UTS #39 Unicode security checks.
#derive(Eq, Debug)
pub(all) struct SecurityConfig {
  level : RestrictionLevel
  allow_unassigned : Bool
  check_trojan : Bool
}

///|
/// Library preset for `SecurityConfig`: `ModeratelyRestrictive`, unassigned
/// disallowed, Trojan Source BiDi check enabled.
pub let security_config : SecurityConfig = {
  level: ModeratelyRestrictive,
  allow_unassigned: false,
  check_trojan: true,
}

///|
/// Resolve a `SecurityConfig` through `@moonknob.Merge` (`Preset < Config < Flat`).
#callsite(autofill(loc))
pub fn resolve_security_config(
  config~ : SecurityConfig = security_config,
  level? : RestrictionLevel,
  allow_unassigned? : Bool,
  check_trojan? : Bool,
  wins~ : @moonknob.Wins = Extra,
  clash~ : @moonknob.OnClash[SecurityConfig] = Ignore,
  loc~ : SourceLoc,
) -> SecurityConfig {
  let m = @moonknob.Merge::new(wins)
  let merged : SecurityConfig = {
    level: m.pick("level", config.level, level),
    allow_unassigned: m.pick(
      "allow_unassigned",
      config.allow_unassigned,
      allow_unassigned,
    ),
    check_trojan: m.pick("check_trojan", config.check_trojan, check_trojan),
  }
  m.settle(
    clash,
    config,
    merged,
    "moonucd: security_config and arguments",
    loc~,
  )
}
