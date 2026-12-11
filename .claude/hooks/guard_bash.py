#!/usr/bin/env python3
"""PreToolUse hook for Bash. Two gates, both answered with "ask" so the user decides:

1. create_dmg.sh being *run* (not read). Every run rebuilds, signs and notarizes; there is no dry
   run. On 2026-12-11 `./create_dmg.sh --help` started a rebuild beside a published DMG. The
   script now refuses arguments itself, which is the real fix; this stays as the second layer,
   and for checkouts older than that fix.
2. `gh pr merge` with no independent verification recorded for the commit being merged
   (.claude/state/verified-<sha>, written by the merge-verifier agent). The commit is the pull
   request's head as GitHub holds it, since that is what gets merged: the local HEAD is a
   different commit whenever another branch is checked out or a commit is not pushed.

Anything unexpected exits 0 and is written to hooks.log: a broken guard must not block ordinary
work, and must not be silent about being broken.
"""
import json
import os
import re
import subprocess
import sys

from _common import ROOT, STATE, commands, log, program, segments, started

HOOK = "guard_bash"
# gh flags that take a value, so the value is not mistaken for the pull request
VALUE_FLAGS = {"-R", "--repo", "-b", "--body", "-F", "--body-file", "-t", "--subject",
               "-A", "--author-email", "--match-head-commit"}


def ask(reason):
    log(HOOK, "ask: " + reason)
    print(json.dumps({"hookSpecificOutput": {
        "hookEventName": "PreToolUse",
        "permissionDecision": "ask",
        "permissionDecisionReason": reason}}))
    sys.exit(0)


def runs_script(command, name):
    return any(os.path.basename(w[0].strip("'\"")) == name for w in segments(command))


def merge_target(command):
    """(selector, repo) of a `gh pr merge` invocation, or None when there is none.

    selector is the number, URL or branch given, or None for "this branch's pull request".
    Flags may sit anywhere: `gh -R owner/repo pr merge 148` is a merge too. The repository is
    the one gh itself would use: -R/--repo, else a GH_REPO= written before the command.
    """
    for assignments, w in commands(command):
        if program(w) != "gh":
            continue
        repo, plain, i = None, [], 1
        while i < len(w):
            word = w[i]
            if word in VALUE_FLAGS:
                if word in ("-R", "--repo") and i + 1 < len(w):
                    repo = w[i + 1]
                i += 2
                continue
            if word.startswith("--repo="):
                repo = word.split("=", 1)[1]
            elif not word.startswith("-"):
                plain.append(word)
            i += 1
        if plain[:2] == ["pr", "merge"]:
            return (plain[2] if len(plain) > 2 else None, repo or assignments.get("GH_REPO") or None)
    return None


def head_sha(selector, repo):
    """The head commit of the pull request, asked of GitHub. None when it cannot be found."""
    cmd = ["gh", "pr", "view"] + ([selector] if selector else []) + (["-R", repo] if repo else [])
    try:
        out = subprocess.run(cmd + ["--json", "headRefOid", "-q", ".headRefOid"],
                             cwd=ROOT, capture_output=True, text=True, timeout=12)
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
        ask("create_dmg.sh rebuilds, signs and notarizes the DMG on every run; there is no dry "
            "run. Approve only if a rebuild was asked for.")

    target = merge_target(command)
    if target is not None:
        sha = head_sha(*target)
        if sha is None:
            ask("Could not work out which commit this merge is for, so no independent "
                "verification could be looked up.")
        if not os.path.exists(os.path.join(STATE, "verified-" + sha)):
            ask("No independent verification is recorded for " + sha[:9] + ". Run the "
                "merge-verifier agent on this branch first, or approve to merge without it.")
        log(HOOK, "merge of " + sha[:9] + " has a verification on record")


if __name__ == "__main__":
    started(HOOK)
    try:
        main()
    except SystemExit:
        raise
    except Exception as e:
        log(HOOK, "error: %r" % (e,))
