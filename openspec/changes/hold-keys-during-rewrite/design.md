# Design

## Context

`TextConverter.retype` runs on `injectQueue`: N backspaces at 3 ms each, a 20 ms settle, then one
Unicode insert. `KeyboardMonitor`'s tap is listen-only (active only for a Caps Lock trigger and in the
App Store build), and it lives on the main run loop. A listen-only tap can see a key but cannot stop it,
which is why the current design can only *notice* a key typed during the rewrite (`noteRealUserEvent`)
and abort. The key is already in the document by then.

The window is short, about 3 ms a character plus 20 ms, so roughly 40–60 ms for a typical word. That is
why the field rate is about 1 in 184 rather than the Windows rate. It is still a corruption of the
user's text, and it hits fast typists most.

## Goals / Non-Goals

**Goals:**
- No key typed during a rewrite lands inside it. Held keys arrive after the rewrite, in order, in the
  converted layout.
- Outside a rewrite, the app is no more in the input path than it is today.

**Non-Goals:**
- Changing the main tap's mode, or the App Store build's tap.
- The clipboard/selection path (`convertViaClipboard`). It is user-initiated and has no erase gap.

## Decisions

### 1. A second, active tap, enabled only for the length of a rewrite

The hold tap is created once at startup, disabled, at the head of the HID stream
(`.headInsertEventTap`), so a swallowed key never reaches the main listen-only tap. It is enabled just
before the first backspace and disabled once the queue has drained.

It runs on a dedicated thread with its own run loop, not on the main one. An active tap is in the input
path for every app: if its run loop stalls, typing stalls system-wide. That is the opposite of what
1.7.4 just fixed, so the tap that can hold keys must never share the main thread.

*Alternative considered:* switch the main tap to active permanently. Rejected: that puts the app in the
input path all the time, on the thread that asks other apps questions.

### 2. Hold everything, in order

Hold key-down, key-up and flags-changed events: letting a Shift-up through ahead of the letter it was
held for changes that letter. Events carrying the retype marker (`kSwitcher3wEventMarker`) pass through.
Held events are re-posted with a separate replay marker, so the hold tap lets them through. The main tap
treats them as user typing, because they are, and they enter the word buffer in the order they arrive.

### 3. No rewrite over a key that already landed

The hold is set up, and only then is the "real input since the boundary" flag checked. If a key arrived
before the hold took effect, nothing has been erased yet, so the rewrite is skipped and the text is left
exactly as typed. This is the same rule as the Windows `TryBeginHold`.

### 4. Release after the layout switch

Held keys are delivered from the completion path, after `LayoutSwitcher.switchTo`, so they render in the
converted layout. Keys typed while the queue drains join its back, and the hold ends only when the queue
is found empty. Replay is paced, with a few ms between events, for the same reason the erase is.

### 5. Bounded

A hold that has not ended after 4 s ends anyway and flushes the queue. No rewrite takes that long, and a
stuck one must not take the keyboard with it. The log records `hold: N key(s)` and never the keys.

## Risks / Trade-offs

- [An active tap is in the input path] → only while a rewrite runs (about 50 ms), on its own thread,
  capped at 4 s.
- [The process dies mid-hold] → the held keys, at most a handful, are lost. They are not typed into the
  wrong place, which is the defect being fixed.
- [Tap ordering between the two taps] → verified on a real build: a held key must not reach the main tap
  before its replay (task 1.2).
- [Permission] → an active tap needs Accessibility, which the direct build requires anyway. If the hold
  tap cannot be created, the app logs it and falls back to today's abort-and-restore.

## Migration Plan

No settings. Ships as a macOS release after 1.7.4. Rollback is a revert, or disabling the hold tap,
which restores the abort-and-restore path.
