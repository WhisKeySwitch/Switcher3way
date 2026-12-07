#!/usr/bin/env python3
"""List the dictionary words that are correctly written with two initial capitals.

For openspec/changes/correct-two-initial-capitals. The capital correction lowers the second
capital of a word such as "ВІтаю"; the few real words of that shape must be left alone, and
they are kept in two identical tables:

    Sources/Switcher3wCore/CapitalCorrection.swift       (TwoCapitalWords.words)
    windows/src/Switcher3way.Core/CapitalCorrection.cs   (TwoCapitalWords.Words)

    python3 scripts/two-capital-sweep.py           # print every entry of the shape, by dictionary
    python3 scripts/two-capital-sweep.py --check   # exit 1 if a table lacks a 5+ letter entry,
                                                   # or the two tables differ
"""
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
DICTS = ROOT / "windows/src/Switcher3way.Dictionaries/dict"
SWIFT = ROOT / "Sources/Switcher3wCore/CapitalCorrection.swift"
CSHARP = ROOT / "windows/src/Switcher3way.Core/CapitalCorrection.cs"
FLOOR = 5   # SoftGates.shiftSlipFloor


def shaped(word: str) -> bool:
    return (len(word) >= 3 and word.isalpha() and word[0].isupper() and word[1].isupper()
            and not any(c.isupper() for c in word[2:]))


def sweep() -> dict[str, list[str]]:
    out = {}
    for dic in sorted(DICTS.glob("*.dic")):
        with dic.open(encoding="utf-8", errors="replace") as f:
            out[dic.stem] = [w for w in (line.split("/")[0].strip() for line in f) if shaped(w)]
    return out


def table(path: Path, marker: str) -> set[str]:
    src = path.read_text(encoding="utf-8")
    body = src[src.index(marker):]
    body = body[: body.index("]" if path.suffix == ".swift" else "};")]
    return set(re.findall(r'"([^"]+)"', body))


def main() -> None:
    found = sweep()
    total = sum(len(v) for v in found.values())
    long = sorted({w.lower() for v in found.values() for w in v if len(w) >= FLOOR})
    for lang, words in found.items():
        print(f"{lang}: {len(words)} — " + " ".join(sorted(words, key=len)))
    print(f"total {total}; {len(long)} of {FLOOR}+ letters: " + " ".join(long))
    if "--check" in sys.argv:
        swift, cs = table(SWIFT, "static let words"), table(CSHARP, "HashSet<string> Words")
        problems = [f"missing from both tables: {w}" for w in long if w not in swift and w not in cs]
        problems += [f"missing from the Swift table: {w}" for w in long if w in cs and w not in swift]
        problems += [f"missing from the C# table: {w}" for w in long if w in swift and w not in cs]
        if swift != cs:
            problems.append(f"the tables differ: {sorted(swift ^ cs)}")
        if problems:
            sys.exit("\n".join(problems))
        print("tables are complete and identical")


if __name__ == "__main__":
    main()
