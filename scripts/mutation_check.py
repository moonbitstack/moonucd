#!/usr/bin/env python3
"""Break one line at a time and check that a test notices.

    python scripts/mutation_check.py
    python scripts/mutation_check.py --only 1
"""

import argparse
import re
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent

MUTATIONS = [
    (
        "src/case.mbt",
        "  if ch == 'Σ' && final_sigma(chars, i) {",
        "  if ch == 'Σ' && false {",
        "Final_Sigma context check disabled on lowercase",
    ),
    (
        "src/width/cluster.mbt",
        "    if bw == 2 && @moonucd.has(base, Emoji) {\n      return (1, false)\n    }",
        "    if bw == 2 && @moonucd.has(base, Emoji) {\n      return (2, false)\n    }",
        "VS15 text presentation narrowing branch ignored",
    ),
    (
        "src/trie/trie.mbt",
        "    let blk = u16_le(self.bmp_index, (cp >> 6) * 2)\n    (blk << 6) | (cp & 0x3F)",
        "    let blk = u16_le(self.bmp_index, (cp >> 6) * 2)\n    (blk << 5) | (cp & 0x3F)",
        "CodePointTrie BMP shift corrupted (<< 5 instead of << 6)",
    ),
    (
        "src/security/trojan.mbt",
        "    } else if cp == 0x202A || cp == 0x202B || cp == 0x202D || cp == 0x202E {",
        "    } else if cp == 0x202A || cp == 0x202B || cp == 0x202D {",
        "RLO (U+202E) omitted from CVE-2021-42574 BiDi Trojan detector",
    ),
    (
        "src/normalize/normalize.mbt",
        "      if a.ccc > 0 && b.ccc > 0 && a.ccc > b.ccc {",
        "      if a.ccc > 0 && b.ccc > 0 && a.ccc < b.ccc {",
        "canonical ordering sorts the marks by descending combining class",
    ),
    (
        "src/segment/span.mbt",
        "  if at < 0 || at >= s.length() {",
        "  if at >= s.length() {",
        "a negative offset is reported as the piece at the start of the string",
    ),
    (
        "src/linebreak/stream.mbt",
        "fn is_mandatory_cls(cls : Int32) -> Bool {\n  cls == lb_bk || cls == lb_cr || cls == lb_lf || cls == lb_nl\n}",
        "fn is_mandatory_cls(cls : Int32) -> Bool {\n  cls == lb_sp || cls == lb_cr || cls == lb_lf || cls == lb_nl\n}",
        "a mandatory break is reported as an optional one",
    ),
    (
        "src/name/name.mbt",
        '  "HANGUL SYLLABLE " +',
        '  "HANGUL SYLLABLES " +',
        "the Hangul name rule spells its prefix wrong",
    ),
]

FAILED = re.compile(r"^\[[^\]]+\] test [^ ]+ \(\"([^\"]+)\"\) failed", re.M)
FAILED_PANIC = re.compile(r"^\[[^\]]+\] test ([^ ]+) failed", re.M)


def run_tests(target_dir=None):
    cmd = ["moon", "test", "--target", "native"]
    if target_dir:
        cmd += ["--target-dir", target_dir, "-j", "4"]
    result = subprocess.run(
        cmd,
        cwd=ROOT,
        capture_output=True,
        text=True,
        encoding="utf-8",
        errors="replace",
    )
    out = result.stdout + result.stderr
    names = FAILED.findall(out) or FAILED_PANIC.findall(out)
    return result.returncode, names, out


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--only", type=int, help="run the mutation with this number")
    parser.add_argument("--target-dir", default="E:/moonstack-e2e/build/moonucd")
    args = parser.parse_args()

    clean, _, _ = run_tests(args.target_dir)
    if clean != 0:
        sys.exit("the tests are already failing; nothing to learn from a mutation")

    caught = 0
    total = 0
    for i, (rel, old, new, note) in enumerate(MUTATIONS, start=1):
        if args.only is not None and args.only != i:
            continue
        total += 1
        path = ROOT / rel
        original = path.read_text(encoding="utf-8")
        if original.count(old) != 1:
            print(f"{i}. {rel}: the line to break is not there exactly once")
            continue
        path.write_text(original.replace(old, new), encoding="utf-8", newline="\n")
        try:
            code, names, _ = run_tests(args.target_dir)
        finally:
            path.write_text(original, encoding="utf-8", newline="\n")
        if code == 0:
            print(f"{i}. {rel}: {note}\n   NOT CAUGHT: every test still passes")
            continue
        caught += 1
        shown = ", ".join(dict.fromkeys(names)) or "the build stopped"
        print(f"{i}. {rel}: {note}\n   rc={code}, caught by: {shown}")

    print(f"{caught} of {total} mutations were caught")
    return 0 if caught == total else 1


if __name__ == "__main__":
    sys.exit(main())
