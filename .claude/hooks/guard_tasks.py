#!/usr/bin/env python3
"""PreToolUse hook for Edit/Write: a task in an OpenSpec tasks.md may not be ticked while the
decision core has changes newer than its last passing test run.

"Changes" are the files this branch differs in from origin/main, committed or not. For each side
whose files changed (Swift core, C# core) the newest such file must be older than the stamp
record_tests.py left. On 2026-12-11 "357 passed" was written into a task record before the run,
and the run failed two tests.

Only the cores are checked: they are what this Mac can test. The Windows app and the macOS app
are not covered and a tick about them is not stopped here.
"""
import json
import os
import re
import subprocess
import sys

from _common import ROOT, STATE, log, started

HOOK = "guard_tasks"
SIDES = {
    "swift": (("Sources/Switcher3wCore/", "Tests/Switcher3wCoreTests/",
               "Sources/Switcher3wLicence/", "Tests/Switcher3wLicenceTests/", "Package.swift"),
              "tests-swift.ok", "swift test"),
    "dotnet": (("windows/src/Switcher3way.Core/", "windows/tests/Switcher3way.Core.Tests/"),
               "tests-dotnet.ok",
               "DOTNET_ROLL_FORWARD=LatestMajor dotnet test windows/tests/Switcher3way.Core.Tests"),
}
TICK = re.compile(r"^\s*- \[[xX]\]", re.M)


def git(*args):
    return subprocess.run(["git"] + list(args), cwd=ROOT, capture_output=True, text=True, timeout=10).stdout


def changed_files():
    base = git("merge-base", "HEAD", "origin/main").strip()
    names = set(git("diff", "--name-only", base).split("\n")) if base else set()
    names |= set(git("ls-files", "--others", "--exclude-standard").split("\n"))
    return {n for n in names if n}


def adds_a_tick(tool, inp, path):
    if tool == "Write":
        try:
            before = open(path, encoding="utf-8").read()
        except OSError:
            before = ""
        return len(TICK.findall(inp.get("content", ""))) > len(TICK.findall(before))
    edits = inp.get("edits") or [inp]
    return any(len(TICK.findall(e.get("new_string", ""))) > len(TICK.findall(e.get("old_string", "")))
               for e in edits)


def main():
    data = json.load(sys.stdin)
    inp = data.get("tool_input", {})
    path = inp.get("file_path", "") or ""
    rel = os.path.relpath(path, ROOT) if os.path.isabs(path) else path
    if not re.fullmatch(r"openspec/changes/(?!archive/)[^/]+/tasks\.md", rel.replace(os.sep, "/")):
        return
    if not adds_a_tick(data.get("tool_name", ""), inp, path):
        return

    stale = []
    files = changed_files()
    for side, (prefixes, stamp, command) in SIDES.items():
        mine = [f for f in files if f.startswith(prefixes)]
        times = [os.path.getmtime(os.path.join(ROOT, f)) for f in mine if os.path.exists(os.path.join(ROOT, f))]
        if not mine:
            continue
        stamp_path = os.path.join(STATE, stamp)
        stamped = os.path.getmtime(stamp_path) if os.path.exists(stamp_path) else 0
        if not times or max(times) > stamped:
            stale.append(command)
    if stale:
        log(HOOK, "deny: tick in %s, no passing run after the last change: %s" % (rel, " ; ".join(stale)))
        print(json.dumps({"hookSpecificOutput": {
            "hookEventName": "PreToolUse",
            "permissionDecision": "deny",
            "permissionDecisionReason":
                "A task is being ticked while the decision core has changes with no passing test run "
                "after them. Run the full suite, unfiltered, and read its result first: "
                + " ; ".join(stale)}}))


if __name__ == "__main__":
    started(HOOK)
    try:
        main()
    except Exception as e:  # fail open, but not silently
        log(HOOK, "error: %r" % (e,))
