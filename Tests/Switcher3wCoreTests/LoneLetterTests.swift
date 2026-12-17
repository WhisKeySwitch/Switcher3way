import XCTest
@testable import Switcher3wCore

/// A lone letter typed straight before a converting word follows it: `я з тобою` typed on the
/// English layout came out as `z p тобою` (Windows, 17 December 2026). The rule and its
/// measurement live in the Windows core (`Lone_letters_follow_the_word_after_them`); these cases
/// pin the same behaviour here.
@MainActor
final class LoneLetterTests: XCTestCase {

    /// One-key words: the renderer maps (first key code, layout) to text; `words` are "lang:text".
    private func tracker(_ renders: [String: String], words: Set<String>) -> PhraseTracker {
        PhraseTracker(render: { keys, layoutID in renders["\(keys[0].keyCode):\(layoutID)"] },
                      isWord: { text, lang in words.contains("\(lang):\(text)") })
    }

    private func key(_ code: UInt16) -> [TypedKey] { [TypedKey(keyCode: code, shift: false, caps: false)] }

    private let renders = ["1:uk": "я", "2:uk": "з", "3:uk": "ч", "4:uk": "ф"]
    private let words: Set<String> = ["uk:я", "uk:з", "en:a"]

    func testLoneLettersBeforeAConvertingWordFollowIt() {
        let t = tracker(renders, words: words)
        t.record(keys: key(1), shownText: "z", spacesAfter: 1, kind: .unrecognised(lang: "en"))
        t.record(keys: key(2), shownText: "p", spacesAfter: 1, kind: .unrecognised(lang: "en"))
        // Before a single winner and before a word converted on the preference alike.
        XCTAssertEqual(t.correction(toLang: "uk", layoutID: "uk")?.newSegment, "я з ")
        XCTAssertEqual(t.heldCorrection(toLang: "uk", layoutID: "uk")?.newSegment, "я з ")
    }

    func testALetterThatBecomesNoWordStaysAndEndsTheWalk() {
        let t = tracker(renders, words: words)
        t.record(keys: key(1), shownText: "z", spacesAfter: 1, kind: .unrecognised(lang: "en"))
        t.record(keys: key(3), shownText: "x", spacesAfter: 1, kind: .unrecognised(lang: "en"))
        XCTAssertNil(t.correction(toLang: "uk", layoutID: "uk"), "x would be ч, and z does not touch the conversion")
    }

    func testALetterThatIsAWordWhereItWasTypedStays() {
        let t = tracker(renders, words: words)
        t.record(keys: key(4), shownText: "a", spacesAfter: 1, kind: .unrecognised(lang: "en"))
        XCTAssertNil(t.correction(toLang: "uk", layoutID: "uk"))
    }

    func testALongerWordBetweenEndsTheWalk() {
        let t = tracker(renders, words: words)
        t.record(keys: key(1), shownText: "z", spacesAfter: 1, kind: .unrecognised(lang: "en"))
        t.record(keys: key(2), shownText: "plan", spacesAfter: 1, kind: .neutral)
        XCTAssertNil(t.correction(toLang: "uk", layoutID: "uk"))
    }

    func testTheSwitchTurnsItOff() {
        PhraseTracker.carriesLoneLetters = false
        defer { PhraseTracker.carriesLoneLetters = true }
        let t = tracker(renders, words: words)
        t.record(keys: key(1), shownText: "z", spacesAfter: 1, kind: .unrecognised(lang: "en"))
        XCTAssertNil(t.correction(toLang: "uk", layoutID: "uk"))
    }
}
