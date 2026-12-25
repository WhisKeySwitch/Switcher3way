#!/usr/bin/env python3
"""Count manual-trigger presses that followed a word the app kept, from a macOS debug log.

A press is a `trigger: CONVERT` line that is followed by a `manual: N candidate(s)` line
before the next press (so something was converted; `RECONVERT` lines are further taps of
the same cycle and are not counted). The word it acted on is taken as the last `auto:`
decision since the previous press, with the `nway:` line written just before that decision.
Prints counts only, never words.

Usage: triggers-after-a-keep.py <switcher3w.log> [cutoff "YYYY-MM-DD HH:MM"]
"""
import re, sys, collections
lines = open(sys.argv[1], encoding='utf-8', errors='replace').read().splitlines()
cutoff = sys.argv[2] if len(sys.argv) > 2 else None
presses = []          # (last auto line, nway line before it)
lastauto = lastnway = None; nway_for_auto = None; pending = None
for l in lines:
    if cutoff and l[:16] > cutoff: break
    if ': nway: ' in l: lastnway = l
    elif re.search(r': auto: (keep|convert|ambiguous|held|fired|defer)', l):
        lastauto, nway_for_auto = l, lastnway
    elif ': trigger: CONVERT' in l:
        pending = (lastauto, nway_for_auto); lastauto = nway_for_auto = None
    elif ': trigger: ' in l and 'RECONVERT' not in l:
        pending = None if 'nothing' in l else pending
    elif ': manual: ' in l and 'candidate' in l and pending:
        presses.append(pending); pending = None
reasons = collections.Counter(); sib = collections.Counter()
for auto, nway in presses:
    if not auto: reasons['no auto decision since the previous press'] += 1; continue
    m = re.search(r': auto: (\w+)(?: — )?([^\[(]*)', auto)
    verb = m.group(1) if m else '?'
    key = verb if verb in ('held', 'convert', 'converted', 'fired') else verb + ' — ' + m.group(2).strip()[:60]
    reasons[key] += 1
    if 'already a word' in auto:
        n = re.search(r"is a valid (\w+) word \[(.*)\]", nway or '')
        if not n: sib['unclassifiable'] += 1; continue
        cur, dump = n.group(1), n.group(2)
        ru = re.search(r"ru:'[^']*' VALID", dump); uk = re.search(r"uk:'[^']*' VALID", dump)
        if ru and uk: sib[f'valid in ru and uk, {cur} layout active'] += 1
        else: sib[f'valid in {cur} only among ru/uk' if cur in ('ru','uk') else f'{cur} layout active, not both ru and uk'] += 1
print(f'trigger presses that converted something: {len(presses)}')
for k, v in reasons.most_common(): print(f'  {v:4}  {k}')
print('of those kept as already a word:')
for k, v in sib.most_common(): print(f'  {v:4}  {k}')
