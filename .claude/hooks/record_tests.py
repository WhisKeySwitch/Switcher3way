#!/usr/bin/env python3
"""PostToolUse hook for Bash: remember that a test suite ran and passed.

Writes .claude/state/tests-swift.ok or tests-dotnet.ok when the command *ran* the whole suite AND
its output proves the whole suite passed. The stamp is read by guard_tasks.py.

Both halves are needed, and the first version had neither:

- The command has to be `swift test` / `dotnet test` itself, unfiltered. A command that merely
  mentions the words (`echo swift test`, a grep for them) is not a run.
- The proof has to be the total. XCTest prints one `Executed N tests` line per sub-suite before
  the one for everything, so a truncated run (`| head`) showed a passing sub-suite and was
  stamped: the first stamp this hook ever wrote read "Executed 6 tests" for a suite of 207.
  The Swift stamp now needs the `Test Suite 'All tests' passed` line and reads the count under it.
  A run piped through `tail` still stamps, correctly: the total is in what it kept.

A run whose output lacks that proof leaves no stamp and says so in hooks.log.
"""
import json
import os
import re
import sys

from _common import ROOT, STATE, log, now, program, segments, started

HOOK = "record_tests"
PARTIAL = ("--filter", "--skip", "--list-tests", "-l", "-t", "--no-build")
# `swift test` flags that take a value. Any other bare word after `swift test` is taken as
# something narrowing the run, and the run is not stamped.
SWIFT_VALUE_FLAGS = {"-c", "--configuration", "--package-path", "--scratch-path", "--build-path",
                     "--cache-path", "-Xswiftc", "-Xcc", "-Xlinker", "-Xcxx", "--num-workers",
                     "-j", "--jobs", "--triple", "--arch", "--sanitize", "--toolchain",
                     "--xunit-output"}


def text_of(response):
    if isinstance(response, str):
        return response
    if isinstance(response, dict):
        return "\n".join(str(response.get(k, "")) for k in ("stdout", "stderr", "output", "content"))
    return str(response)


def narrowed(name, args):
    """True when the arguments after `<name> test` run less than the whole suite."""
    if any(a == p or a.startswith(p + "=") for a in args for p in PARTIAL):
        return True
    if name == "dotnet":
        # `dotnet test <project>` is the whole of this repository's one test project, but
        # everything after a bare `--` goes to the runner and can select tests (NUnit.Where=…)
        return "--" in args
    skip = False
    for a in args:
        if skip:
            skip = False
        elif a in SWIFT_VALUE_FLAGS or re.fullmatch(r"\d*(>>?|<)", a):
            skip = True  # the next word is this flag's value, or a redirection's file
        elif not a.startswith("-") and not re.fullmatch(r"\d*(>>?|<)\S+", a):
            return True  # `swift test` takes no bare argument: this is a path or a test name
    return False


def runs_suite(command, name):
    """True when a simple command in `command` is `<name> test` with nothing narrowing it.

    The program is matched without its path, so /usr/bin/swift and `xcrun swift` count.
    """
    return any(program(words) == name and words[1:2] == ["test"] and not narrowed(name, words[2:])
               for words in segments(command))


def swift_bundles_declared():
    """How many test bundles `swift test` should report: the `.testTarget(` entries in Package.swift.

    1 when Package.swift cannot be read (the hook's own tests run without one), which is the
    old single-bundle rule.
    """
    try:
        with open(os.path.join(ROOT, "Package.swift")) as f:
            return max(1, len(re.findall(r"\.testTarget\(", f.read())))
    except OSError:
        return 1


def swift_pass(out, bundles=None):
    """The summed total of a fully passing `swift test`, or None.

    `swift test` runs each test bundle on its own and prints a `Test Suite 'All tests'` block for
    each (two since December 2026: the licence tests, then the core). Every block that started must
    have passed, and there must be at least as many as Package.swift declares: taking the first
    block alone stamped the 12 licence tests as the whole suite, and a core bundle that crashed or
    was cut off by `| head` after it would have left the stamp in place. The count of each is the
    one printed directly under its `passed` line, not the first or the last `Executed` line.
    """
    if re.search(r"with [1-9]\d* failures?|Test Suite '[^']*' failed|error: fatalError|error: Exited with", out):
        return None
    started = len(re.findall(r"Test Suite 'All tests' started", out))
    totals = re.findall(r"Test Suite 'All tests' passed[^\n]*\n\s*"
                        r"Executed ([1-9]\d*) tests?, with (?:(\d+) tests? skipped and )?0 failures", out)
    expected = swift_bundles_declared() if bundles is None else bundles
    if not totals or len(totals) < expected or (started and len(totals) != started):
        return None
    tests = sum(int(t) for t, _ in totals)
    skipped = sum(int(k or 0) for _, k in totals)
    skip = "with %d test%s skipped and " % (skipped, "" if skipped == 1 else "s") if skipped else "with "
    parts = " + ".join(t for t, _ in totals)
    where = "All tests" if len(totals) == 1 else "All tests, %d bundles: %s" % (len(totals), parts)
    return "Executed %d tests, %s0 failures (%s)" % (tests, skip, where)


def dotnet_pass(out):
    """The summary line of a fully passing `dotnet test`, or None."""
    if re.search(r"Failed!\s+-|error [A-Z]+\d+:|Build FAILED", out):
        return None
    ok = re.search(r"Passed!\s+-\s+Failed:\s+0,\s+Passed:\s+([1-9]\d*)", out)
    return ok.group(0) if ok else None


def main():
    data = json.load(sys.stdin)
    command = data.get("tool_input", {}).get("command", "") or ""
    out = text_of(data.get("tool_response", ""))

    for suite, check, name in (("swift", swift_pass, "tests-swift.ok"),
                               ("dotnet", dotnet_pass, "tests-dotnet.ok")):
        if not runs_suite(command, suite):
            continue
        line = check(out)
        if line is None:
            log(HOOK, "%s test ran, no stamp: the output does not show the whole suite passing" % suite)
            continue
        os.makedirs(STATE, exist_ok=True)
        with open(os.path.join(STATE, name), "w") as f:
            f.write(now() + "  " + line + "\n")
        log(HOOK, "stamped %s: %s" % (name, line))


if __name__ == "__main__":
    started(HOOK)
    try:
        main()
    except Exception as e:  # never disturb the command that just ran
        log(HOOK, "error: %r" % (e,))
