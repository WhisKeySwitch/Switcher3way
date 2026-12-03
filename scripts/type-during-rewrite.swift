// Measurement for openspec/changes/hold-keys-during-rewrite, tasks 1.1 and 3.1.
//
// Types the way a fast typist does: a word in the wrong layout, a space, and then the first letter
// of the next word a set time after the space, which is while Switcher3way is rewriting the word.
// The keys carry no marker, so the app sees them as a person's. It then reads the line back from
// TextEdit and prints what ended up on screen for each gap.
//
//   1. Switcher3way running, auto-fix on, debug logging on.
//   2. swift scripts/type-during-rewrite.swift
//
// It opens a new TextEdit document itself and types only while TextEdit is frontmost; if anything
// else comes to the front it stops. Each trial starts on the enabled English layout.
//
// With the hold: no line is damaged. A letter typed while the word is being rewritten is held and
// arrives after it ("привіт д"). A letter typed sooner than that, while the app is still deciding
// (about 90 ms after the space on the test Mac), is already in the document, so the app leaves the
// line as typed ("ghbdsn l"). Without the hold, 1.7.4 erased that letter or garbled the line.
import AppKit
import ApplicationServices
import Carbon

guard AXIsProcessTrusted() else { print("This terminal is not trusted for Accessibility."); exit(1) }

let gapsMs = [0, 10, 20, 40, 60, 80, 120, 150, 250]
let word: [CGKeyCode] = [5, 4, 11, 2, 1, 45]     // g h b d s n on US = "привіт" on Ukrainian
let space: CGKeyCode = 49, nextLetter: CGKeyCode = 37 /* l = "д" */, returnKey: CGKeyCode = 36

func frontIsTextEdit() -> Bool { NSWorkspace.shared.frontmostApplication?.bundleIdentifier == "com.apple.TextEdit" }
func key(_ code: CGKeyCode) {
    guard frontIsTextEdit() else { print("TextEdit is no longer frontmost — stopping."); exit(1) }
    let src = CGEventSource(stateID: .hidSystemState)
    CGEvent(keyboardEventSource: src, virtualKey: code, keyDown: true)?.post(tap: .cghidEventTap)
    usleep(8_000)
    CGEvent(keyboardEventSource: src, virtualKey: code, keyDown: false)?.post(tap: .cghidEventTap)
}
/// The first enabled keyboard layout whose language is English (US, ABC, U.S. International…).
/// The letter keys used here sit in the same places on all of them.
func selectUS() -> Bool {
    let filter = [kTISPropertyInputSourceCategory as String: kTISCategoryKeyboardInputSource as String] as CFDictionary
    guard let list = TISCreateInputSourceList(filter, false)?.takeRetainedValue() as? [TISInputSource] else { return false }
    for source in list {
        guard let cap = TISGetInputSourceProperty(source, kTISPropertyInputSourceIsSelectCapable),
              CFBooleanGetValue(Unmanaged<CFBoolean>.fromOpaque(cap).takeUnretainedValue()),
              let langs = TISGetInputSourceProperty(source, kTISPropertyInputSourceLanguages),
              let first = (Unmanaged<CFArray>.fromOpaque(langs).takeUnretainedValue() as? [String])?.first,
              first == "en" else { continue }
        return TISSelectInputSource(source) == noErr
    }
    return false
}
func documentText() -> String? {
    guard let app = NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.TextEdit").first else { return nil }
    let ax = AXUIElementCreateApplication(app.processIdentifier)
    var focused: AnyObject?
    guard AXUIElementCopyAttributeValue(ax, kAXFocusedUIElementAttribute as CFString, &focused) == .success else { return nil }
    var value: AnyObject?
    guard AXUIElementCopyAttributeValue(focused as! AXUIElement, kAXValueAttribute as CFString, &value) == .success else { return nil }
    return value as? String
}

guard selectUS() else { print("No English keyboard layout is enabled."); exit(1) }
let script = "tell application \"TextEdit\"\nactivate\nmake new document\nend tell"
NSAppleScript(source: script)?.executeAndReturnError(nil)
RunLoop.main.run(until: Date().addingTimeInterval(1.5))
guard frontIsTextEdit() else { print("Could not bring TextEdit to the front."); exit(1) }

for gap in gapsMs {
    _ = selectUS()
    usleep(400_000)
    for k in word { key(k); usleep(30_000) }
    key(space)
    usleep(useconds_t(gap * 1000))
    key(nextLetter)
    usleep(900_000)          // let the rewrite, the hold and the replay finish
    key(returnKey)
    usleep(300_000)
}
usleep(500_000)

let lines = (documentText() ?? "").split(separator: "\n", omittingEmptySubsequences: false).map(String.init)
print("gap after the space → what TextEdit shows")
for (i, gap) in gapsMs.enumerated() {
    let line = i < lines.count ? lines[i] : "(missing)"
    // TextEdit capitalises the first letter of a line, so compare without case.
    let l = line.lowercased()
    let verdict = l == "привіт д" ? "converted, letter after it"
                : l == "ghbdsn l" ? "left as typed (no damage, not converted)"
                : "DAMAGED"
    print(String(format: "%4d ms → %@   %@", gap, "\"\(line)\"", verdict))
}
print("\nThen: grep -E 'cycle abort|hold:' ~/Library/Logs/Switcher3w/switcher3w.log | tail -20")
