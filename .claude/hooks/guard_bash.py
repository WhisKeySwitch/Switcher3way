#!/usr/bin/env python3
"""PreToolUse hook for Bash. Two gates, both answered with "ask" so the user decides:

1. create_dmg.sh being *run* (not read). The script has no --help and no dry run: any
   invocation rebuilds, signs and notarizes. On 2026-12-11 `./create_dmg.sh --help` started a
   rebuild beside a published DMG.
2. `gh pr merge` with no independent verification recorded for the commit being merged
   (.claude/state/verified-<sha>, written by the merge-verifier agent).

Anything unexpected exits 0 silently: a broken guard must not block ordinary work.
"""
import json
import os
import re
import subprocess
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
SHELLS = {"bash", "sh", "zsh", "source", ".", "exec", "time", "nohup", "sudo", "env", "command"}


def ask(reason):
    print(json.dumps({"hookSpecificOutput": {
        "hookEventName": "PreToolUse",
        "permissionDecision": "ask",
        "permissionDecisionReason": reason}}))
    sys.exit(0)


def segments(command):
    """Split on shell separators, yielding each simple command's words."""
    for part in re.split(r"\|\||&&|[;|&\n]|\$\(|`", command):
        words = part.strip().lstrip("({ ").split()
        # drop leading VAR=value assignments and wrappers such as `bash`, `env`, `time`
        while words and (re.match(r"^[A-Za-z_][A-Za-z0-9_]*=", words[0]) or words[0] in SHELLS
                         or (words[0].startswith("-") and len(words) > 1)):
            words = words[1:]
        if words:
            yield words


def runs_script(command, name):
    return any(os.path.basename(w[0].strip("'\"")) == name for w in segments(command))


def merge_target(command):
    """The words of a `gh pr merge` invocation, or None."""
    for w in segments(command):
        if w[:3] == ["gh", "pr", "merge"]:
            return w[3:]
    return None


def head_sha(args):
    number = next((a for a in args if a.isdigit()), None)
    try:
        if number:
            out = subprocess.run(["gh", "pr", "view", number, "--json", "headRefOid", "-q", ".headRefOid"],
                                 cwd=ROOT, capture_output=True, text=True, timeout=12)
        else:
            out = subprocess.run(["git", "rev-parse", "HEAD"], cwd=ROOT, capture_output=True, text=True, timeout=5)
        sha = out.stdout.strip()
        return sha if re.fullmatch(r"[0-9a-f]{40}", sha) else None
    except Exception:
        return None


def main():
    try:
        command = json.load(sys.stdin).get("tool_input", {}).get("command", "")
    except Exception:
        return
    if not isinstance(command, str) or not command:
        return

    if runs_script(command, "create_dmg.sh"):
        ask("create_dmg.sh rebuilds, signs and notarizes the DMG on every invocation "
            "(it has no --help and no dry run). Approve only if a rebuild was asked for.")

    args = merge_target(command)
    if args is not None:
        sha = head_sha(args)
        if sha is None:
            ask("Could not work out which commit this merge is for, so no independent "
                "verification could be looked up.")
        if not os.path.exists(os.path.join(ROOT, ".claude", "state", "verified-" + sha)):
            ask("No independent verification is recorded for " + sha[:9] + ". Run the "
                "merge-verifier agent on this branch first, or approve to merge without it.")


if __name__ == "__main__":
    try:
        main()
    except SystemExit:
        raise
    except Exception:
        pass
