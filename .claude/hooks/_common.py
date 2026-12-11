"""Shared by the hooks: where the repository and its per-machine state are, how a shell command
splits into simple commands, and the trace every hook leaves.

The trace exists because every hook fails open. A hook that crashed, a hook that could not start
and a hook that looked and found nothing all leave the user's work untouched, so without a record
they are indistinguishable:

- .claude/state/ran-<hook>   overwritten each time the hook starts (is it running at all?)
- .claude/state/hooks.log    one line per decision and per exception (what did it do?)

SWITCHER3W_HOOK_ROOT and SWITCHER3W_HOOK_STATE redirect both; test_hooks.py uses them so a test
never writes a stamp the real guards would believe.
"""
import os
import re
import shlex
import time

ROOT = os.environ.get("SWITCHER3W_HOOK_ROOT") or os.path.dirname(
    os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
STATE = os.environ.get("SWITCHER3W_HOOK_STATE") or os.path.join(ROOT, ".claude", "state")

LOG_LIMIT = 200_000  # bytes; the older half is dropped past this
WRAPPERS = {"bash", "sh", "zsh", "source", ".", "exec", "time", "nohup", "sudo", "env", "command",
            "xargs"}


def segments(command):
    """Split on shell separators, yielding each simple command's words.

    Leading VAR=value assignments and wrappers such as `bash`, `env`, `xargs` (with their flags)
    are dropped, so the first word is the program that runs. This is a reading of ordinary
    commands, not a shell parser: it is meant to catch a slip, not an evasion.
    """
    for part in re.split(r"\|\||&&|[;|&\n]|\$\(|`", command):
        part = part.strip().lstrip("({ ")
        try:
            words = shlex.split(part)
        except ValueError:  # a quote left open by the split above
            words = part.split()
        while words and (re.match(r"^[A-Za-z_][A-Za-z0-9_]*=", words[0]) or words[0] in WRAPPERS
                         or (words[0].startswith("-") and len(words) > 1)):
            words = words[1:]
        if words:
            yield words


def now():
    return time.strftime("%Y-%m-%d %H:%M:%S")


def started(hook):
    """Mark that the hook ran. Overwritten each time, so it never grows."""
    try:
        os.makedirs(STATE, exist_ok=True)
        with open(os.path.join(STATE, "ran-" + hook), "w") as f:
            f.write(now() + "\n")
    except Exception:
        pass


def log(hook, message):
    """Append one line to hooks.log. Never raises: a trace must not become a failure."""
    try:
        os.makedirs(STATE, exist_ok=True)
        path = os.path.join(STATE, "hooks.log")
        if os.path.exists(path) and os.path.getsize(path) > LOG_LIMIT:
            with open(path, encoding="utf-8", errors="replace") as f:
                lines = f.readlines()
            with open(path, "w", encoding="utf-8") as f:
                f.writelines(lines[len(lines) // 2:])
        with open(path, "a", encoding="utf-8") as f:
            f.write(now() + "  " + hook + ": " + " ".join(str(message).split()) + "\n")
    except Exception:
        pass
