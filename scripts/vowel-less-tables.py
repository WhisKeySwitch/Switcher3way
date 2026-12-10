#!/usr/bin/env python3
"""Compare the two copies of the vowel-less abbreviation table.

The vowel-less held-word rule does not convert a known abbreviation on its own (шт, кг, пн).
The list is kept in two identical tables, and the Swift one is the source:

    Sources/Switcher3wCore/VowelLessAbbreviations.swift       (VowelLessAbbreviations.words)
    windows/src/Switcher3way.Core/VowelLessAbbreviations.cs   (VowelLessAbbreviations.Words)

    python3 scripts/vowel-less-tables.py           # print both tables
    python3 scripts/vowel-less-tables.py --check   # exit 1 if they differ
"""
import io
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
SWIFT = ROOT / "Sources/Switcher3wCore/VowelLessAbbreviations.swift"
CSHARP = ROOT / "windows/src/Switcher3way.Core/VowelLessAbbreviations.cs"


def table(path: Path, marker: str, entry: str, close: str) -> dict[str, set[str]]:
    src = path.read_text(encoding="utf-8")
    if marker not in src:
        sys.exit(f"{path.name}: no table found, has its layout changed?")
    body = src[src.index(marker):]
    out = {}
    for m in re.finditer(entry, body, re.S | re.M):
        block = "\n".join(line.split("//", 1)[0] for line in m.group(2).splitlines())
        out[m.group(1)] = set(re.findall(r'"([^"]+)"', block))
    if not out:
        sys.exit(f"{path.name}: the table is empty, has its layout changed?")
    return out


def main() -> None:
    sys.stdout = io.TextIOWrapper(sys.stdout.buffer, encoding="utf-8")
    sys.stderr = io.TextIOWrapper(sys.stderr.buffer, encoding="utf-8")
    swift = table(SWIFT, "static let words", r'^        "(\w\w)": \[\n(.*?)^        \],', "]")
    cs = table(CSHARP, "Words = new", r'^        \["(\w\w)"\] = new\(\)\s*\{\n(.*?)^        \},', "};")
    for lang in sorted(set(swift) | set(cs)):
        print(f"{lang}: swift {len(swift.get(lang, ()))}, c# {len(cs.get(lang, ()))} — "
              + " ".join(sorted(swift.get(lang, set()) | cs.get(lang, set()))))
    if "--check" not in sys.argv:
        return
    problems = []
    for lang in sorted(set(swift) | set(cs)):
        a, b = swift.get(lang, set()), cs.get(lang, set())
        problems += [f"{lang}: missing from the C# table: {w}" for w in sorted(a - b)]
        problems += [f"{lang}: missing from the Swift table: {w}" for w in sorted(b - a)]
    if problems:
        sys.exit("\n".join(problems))
    print("the tables match")


if __name__ == "__main__":
    main()
