// Measurement for openspec/changes/archive/2026-12-25-convert-a-word-sent-with-enter, task 4.2 (the Mac half of 4.1).
//
// Types a wrong-layout word and Enter, then the next word a set time after the Enter, which is while
// Switcher3way holds the Enter and rewrites the word. Then Shift+Enter with Shift let go before the
// held Enter can be sent on. The keys carry no marker, so the app sees them as a person's. It reads
// the document back from TextEdit and prints what ended up on screen.
//
//   1. Switcher3way running, auto-fix on, "Fix a word sent with Enter" on, debug logging on.
//   2. swift scripts/type-after-enter.swift
//
// It opens a new TextEdit document itself and types only while TextEdit is frontmost; if anything
// else comes to the front it stops. Each trial starts on the enabled English layout.
//
// Expected: every gap gives "привіт" and "друже" on two lines, one line break each, nothing lost or
// doubled. The Shift trials give "привіт" converted and one line break; they cannot show whether
// the held Enter kept its Shift, because TextEdit inserts a plain newline (U+000A) for Shift+Return
// as for Return (measured with Switcher3way quit, 24 December 2026). An earlier version of this
// script expected a line separator (U+2028) there; that was wrong. Check the Shift in an app where
// Shift+Enter differs from Enter, such as Telegram: a new line in the compose box, nothing sent.
import AppKit
import ApplicationServices
import Carbon

guard AXIsProcessTrusted() else { print("This terminal is not trusted for Accessibility."); exit(1) }

let gapsMs = [0, 10, 20, 40, 60, 80, 120, 150, 200, 250, 300]
let shiftReleaseMs = [4, 60]
let first: [CGKeyCode] = [5, 4, 11, 2, 1, 45]    // g h b d s n on US = "привіт" on Ukrainian
let second: [CGKeyCode] = [37, 4, 14, 41, 17]    // l h e ; t = "друже" on Ukrainian
let returnKey: CGKeyCode = 36, shiftKey: CGKeyCode = 56

func frontIsTextEdit() -> Bool { NSWorkspace.shared.frontmostApplication?.bundleIdentifier == "com.apple.TextEdit" }
let src = CGEventSource(stateID: .hidSystemState)
func post(_ code: CGKeyCode, down: Bool, flags: CGEventFlags = []) {
    guard frontIsTextEdit() else { print("TextEdit is no longer frontmost — stopping."); exit(1) }
    let e = CGEvent(keyboardEventSource: src, virtualKey: code, keyDown: down)
    e?.flags = flags
    e?.post(tap: .cghidEventTap)
}
func key(_ code: CGKeyCode) { post(code, down: true); usleep(8_000); post(code, down: false) }
func shift(_ down: Bool) {
    guard frontIsTextEdit() else { print("TextEdit is no longer frontmost — stopping."); exit(1) }
    let e = CGEvent(keyboardEventSource: src, virtualKey: shiftKey, keyDown: down)
    e?.type = .flagsChanged
    e?.flags = down ? .maskShift : []
    e?.post(tap: .cghidEventTap)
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

// A first line the result ignores: the first key after taking focus can be lost.
for k in [CGKeyCode(17), 4, 34, 1] { key(k); usleep(30_000) }   // "this"
key(returnKey)
usleep(400_000)

for gap in gapsMs {
    _ = selectUS()
    usleep(400_000)
    for k in first { key(k); usleep(30_000) }
    key(returnKey)
    usleep(useconds_t(gap * 1000))
    for k in second { key(k); usleep(30_000) }
    usleep(900_000)          // let the rewrite, the hold and the replay finish
    key(returnKey)
    usleep(900_000)
}
for release in shiftReleaseMs {
    _ = selectUS()
    usleep(400_000)
    for k in first { key(k); usleep(30_000) }
    shift(true); usleep(20_000)
    post(returnKey, down: true, flags: .maskShift)
    usleep(useconds_t(release * 1000))
    shift(false)
    usleep(8_000)
    post(returnKey, down: false)
    usleep(900_000)
    key(returnKey)           // an empty line, so each trial ends on its own line
    usleep(600_000)
}
usleep(500_000)

let text = documentText() ?? ""
// Lines split on both separators, each remembering which one ended it.
var lines: [(String, String)] = []
var current = ""
for ch in text {
    if ch == "\n" { lines.append((current, "newline")); current = "" }
    else if ch == "\u{2028}" { lines.append((current, "U+2028")); current = "" }
    else { current.append(ch) }
}
lines.append((current, "end"))
lines.removeFirst()          // the sentinel line

print("gap after the Enter → what TextEdit shows")
var i = 0
for gap in gapsMs {
    let a = i < lines.count ? lines[i] : ("(missing)", "")
    let b = i + 1 < lines.count ? lines[i + 1] : ("(missing)", "")
    i += 2
    // TextEdit capitalises the first letter of a line, so compare without case.
    let ok = a.0.lowercased() == "привіт" && b.0.lowercased() == "друже" && a.1 == "newline" && b.1 == "newline"
    print(String(format: "%4d ms → %@ / %@   %@", gap, "\"\(a.0)\"", "\"\(b.0)\"", ok ? "as expected" : "DIFFERENT"))
}
print("\nShift released after the Enter → what TextEdit shows (converted only: TextEdit cannot show the Shift)")
for release in shiftReleaseMs {
    let a = i < lines.count ? lines[i] : ("(missing)", "")
    let b = i + 1 < lines.count ? lines[i + 1] : ("(missing)", "")
    i += 2
    // Either ending is a line break in TextEdit; only the conversion and a single break are checked.
    let ok = a.0.lowercased() == "привіт" && (a.1 == "newline" || a.1 == "U+2028") && b.0.isEmpty
    print(String(format: "%4d ms → %@ ended by %@, then %@   %@", release, "\"\(a.0)\"", a.1, "\"\(b.0)\"",
                 ok ? "converted" : "DIFFERENT"))
}
if i < lines.count, lines[i...].contains(where: { !$0.0.isEmpty }) {
    print("\nExtra text after the trials: \(lines[i...].map { $0.0 })")
}
print("\nThen: grep -E 'enter:|hold:' ~/Library/Logs/Switcher3w/switcher3w.log | tail -40")
