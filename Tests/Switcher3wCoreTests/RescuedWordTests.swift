import XCTest
@testable import Switcher3wCore

/// A word converted by the gibberish rescue, and what a later phrase correction may do to it.
///
/// Windows field log, 8 December 2026: `Microsoft Store була` typed on the Ukrainian layout.
/// `Ьшскщіщае` was rescued to `Microsoft`, and the correction that `була` started wrote
/// `Ьшскщіщае` back, because a rescued word was filed as defaulted and every defaulted word of
/// another language is re-rendered. No dictionary knows either form of a name; the one on screen
/// is the one to keep. The shared rule: re-render a rescued word only into a real word.
@MainActor
final class RescuedWordTests: XCTestCase {

    /// One-key words: the renderer maps (first key code, layout) to text; `words` are "lang:text".
    private func tracker(_ renders: [String: String], words: Set<String> = []) -> PhraseTracker {
        PhraseTracker(render: { keys, layoutID in renders["\(keys[0].keyCode):\(layoutID)"] },
                      isWord: { text, lang in words.contains("\(lang):\(text)") })
    }

    private func key(_ code: UInt16) -> [TypedKey] { [TypedKey(keyCode: code, shift: false, caps: false)] }

    func testACorrectionDoesNotTurnARescuedNameBackIntoKeyboardMash() {
        let t = tracker(["1:uk": "Ьшскщіщае", "3:uk": "це"], words: ["uk:це"])
        t.record(keys: key(1), shownText: "Microsoft", spacesAfter: 1, kind: .rescued(lang: "en"))
        t.record(keys: key(2), shownText: "Store", spacesAfter: 1, kind: .neutral)
        XCTAssertNil(t.correction(toLang: "uk", layoutID: "uk"), "nothing else to correct: no correction at all")

        t.record(keys: key(3), shownText: "wt", spacesAfter: 1, kind: .defaulted(lang: "en"))
        guard let c = t.correction(toLang: "uk", layoutID: "uk") else { return XCTFail("expected a correction") }
        XCTAssertEqual(c.firstIndex, 2, "starts after the name, which is not touched")
        XCTAssertEqual(c.oldSegment, "wt ")
        XCTAssertEqual(c.newSegment, "це ")
    }

    func testARescuedNameInsideTheSegmentIsReproduced() {
        let t = tracker(["1:uk": "це", "2:uk": "Ьшскщіщае"], words: ["uk:це"])
        t.record(keys: key(1), shownText: "wt", spacesAfter: 1, kind: .defaulted(lang: "en"))
        t.record(keys: key(2), shownText: "Microsoft", spacesAfter: 1, kind: .rescued(lang: "en"))
        guard let c = t.correction(toLang: "uk", layoutID: "uk") else { return XCTFail("expected a correction") }
        XCTAssertEqual(c.oldSegment, "wt Microsoft ")
        XCTAssertEqual(c.newSegment, "це Microsoft ")
        XCTAssertEqual(c.correctedWords[1].kind, .rescued(lang: "en"), "still a rescue, still weak evidence")
    }

    func testARescueIsOverturnedWhenTheResultIsAWord() {
        // The shape said English; the phrase says Russian, and the Russian rendering is a real word.
        let t = tracker(["1:ru": "апка"], words: ["ru:апка"])
        t.record(keys: key(1), shownText: "fgrf", spacesAfter: 1, kind: .rescued(lang: "en"))
        guard let c = t.correction(toLang: "ru", layoutID: "ru") else { return XCTFail("expected a correction") }
        XCTAssertEqual(c.newSegment, "апка ")
        XCTAssertEqual(c.correctedWords[0].kind, .defaulted(lang: "ru"))
    }

    func testWithoutAWordCheckARescuedWordIsLeftAlone() {
        let t = PhraseTracker(render: { _, _ in "апка" })
        t.record(keys: key(1), shownText: "fgrf", spacesAfter: 1, kind: .rescued(lang: "en"))
        XCTAssertNil(t.correction(toLang: "ru", layoutID: "ru"))
    }

    func testARescuedWordDoesNotLockThePhrase() {
        let t = tracker([:])
        t.record(keys: key(1), shownText: "Microsoft", spacesAfter: 1, kind: .rescued(lang: "en"))
        XCTAssertNil(t.lockedLang)
    }

    func testAnUnrecognisedWordStillDoesNotStartACorrection() {
        // Unchanged by this rule, and re-checked because the loop that finds the start was rewritten.
        let t = tracker(["1:uk": "Учсрфтау", "2:uk": "Це"])
        t.record(keys: key(1), shownText: "Exchanfe", spacesAfter: 1, kind: .unrecognised(lang: "en"))
        XCTAssertNil(t.correction(toLang: "uk", layoutID: "uk"))
        t.record(keys: key(2), shownText: "Wt", spacesAfter: 1, kind: .defaulted(lang: "en"))
        XCTAssertEqual(t.correction(toLang: "uk", layoutID: "uk")?.firstIndex, 1)
    }

    func testIsWordIgnoresPunctuationAndShortDictionaryNoise() {
        let dict = FakeDictionary(["en": ["store", "wt"], "uk": ["була"]])
        let resolver = NWayResolver(catalog: Fixture.catalog(), dict: dict, exceptions: FakeExceptions())
        XCTAssertTrue(resolver.isWord("Store,", lang: "en"))
        XCTAssertTrue(resolver.isWord("була", lang: "uk"))
        XCTAssertFalse(resolver.isWord("Ьшскщіщае", lang: "uk"))
        XCTAssertFalse(resolver.isWord("wt", lang: "en"), "a short hit counts only for a word people type")
        XCTAssertFalse(resolver.isWord("...", lang: "en"))
    }
}
