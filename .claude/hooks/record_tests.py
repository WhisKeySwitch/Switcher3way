#!/usr/bin/env python3
"""PostToolUse hook for Bash: remember that a test suite ran and passed.

Writes .claude/state/tests-swift.ok or tests-dotnet.ok when the command was a test run AND its
output shows a pass with no failure. The stamp is read by guard_tasks.py. A run whose output was
filtered so the summary line is missing leaves no stamp: the proof has to be in the output.
"""
import json
import os
import re
import sys
import time

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
STATE = os.path.join(ROOT, ".claude", "state")


def text_of(response):
    if isinstance(response, str):
        return response
    if isinstance(response, dict):
        return "\n".join(str(response.get(k, "")) for k in ("stdout", "stderr", "output", "content"))
    return str(response)


def main():
    data = json.load(sys.stdin)
    command = data.get("tool_input", {}).get("command", "") or ""
    out = text_of(data.get("tool_response", ""))

    stamps = []
    if re.search(r"\bswift\s+test\b", command) and "--filter" not in command:
        ok = re.search(r"Executed \d+ tests?, with (\d+ tests? skipped and )?0 failures", out)
        bad = re.search(r"with [1-9]\d* failures?|error: fatalError", out)
        if ok and not bad:
            stamps.append(("tests-swift.ok", ok.group(0)))
    if re.search(r"\bdotnet\s+test\b", command) and "--filter" not in command:
        ok = re.search(r"Passed!\s+-\s+Failed:\s+0,\s+Passed:\s+(\d+)", out)
        bad = re.search(r"Failed!\s+-|error [A-Z]+\d+:|Build FAILED", out)
        if ok and not bad:
            stamps.append(("tests-dotnet.ok", ok.group(0)))

    if stamps:
        os.makedirs(STATE, exist_ok=True)
        for name, line in stamps:
            with open(os.path.join(STATE, name), "w") as f:
                f.write(time.strftime("%Y-%m-%d %H:%M:%S") + "  " + line + "\n")


if __name__ == "__main__":
    try:
        main()
    except Exception:
        pass
