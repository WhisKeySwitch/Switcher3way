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

from _common import STATE, log, now, segments, started

HOOK = "record_tests"
PARTIAL = ("--filter", "--skip", "--list-tests", "-l", "--no-build")


def text_of(response):
    if isinstance(response, str):
        return response
    if isinstance(response, dict):
        return "\n".join(str(response.get(k, "")) for k in ("stdout", "stderr", "output", "content"))
    return str(response)


def runs_suite(command, program):
    """True when a simple command in `command` is `<program> test` with nothing narrowing it."""
    for words in segments(command):
        if words[:2] == [program, "test"]:
            if not any(w == p or w.startswith(p + "=") for w in words[2:] for p in PARTIAL):
                return True
    return False


def swift_pass(out):
    """The total line of a fully passing `swift test`, or None.

    The count is the one printed directly under `Test Suite 'All tests' passed`, not the first
    or the last `Executed` line in the output: the first is a sub-suite, and the last can be
    anything the same command printed afterwards.
    """
    if re.search(r"with [1-9]\d* failures?|Test Suite '[^']*' failed|error: fatalError", out):
        return None
    total = re.search(r"Test Suite 'All tests' passed[^\n]*\n\s*"
                      r"Executed ([1-9]\d*) tests?, with (?:\d+ tests? skipped and )?0 failures", out)
    return "Executed %s tests, with 0 failures (All tests)" % total.group(1) if total else None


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

    for program, check, name in (("swift", swift_pass, "tests-swift.ok"),
                                 ("dotnet", dotnet_pass, "tests-dotnet.ok")):
        if not runs_suite(command, program):
            continue
        line = check(out)
        if line is None:
            log(HOOK, "%s test ran, no stamp: the output does not show the whole suite passing" % program)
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
