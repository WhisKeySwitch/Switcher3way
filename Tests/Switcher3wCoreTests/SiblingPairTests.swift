import XCTest
@testable import Switcher3wCore

/// openspec/changes/ukrainian-on-the-russian-layout: a word real in both Russian and Ukrainian with
/// different spellings (`мены`/`мені`) does not lock the phrase, and follows the language the phrase
/// reads as alone. The phrase-level measurement is the Windows suite's (`Sibling_pairs_baseline`,
/// `Sibling_pairs_field_cases`); these cases pin the same decisions on the Swift core, including the
/// two constraints the gate required (a near miss is no evidence; a word that locked still guards).
@MainActor
final class SiblingPairTests: XCTestCase {

    private var saved: (Bool, Bool, Bool, Bool) = (true, true, true, true)

    override func setUp() async throws {
        saved = (NWayResolver.siblingPairsUkOnRu, NWayResolver.siblingPairsRuOnUk,
                 NWayResolver.siblingEvidenceSkipsNearMiss, PhraseTracker.siblingPairsStillProtect)
    }

    override func tearDown() async throws {
        (NWayResolver.siblingPairsUkOnRu, NWayResolver.siblingPairsRuOnUk,
         NWayResolver.siblingEvidenceSkipsNearMiss, PhraseTracker.siblingPairsStillProtect) = saved
    }

    private func set(ukOnRu: Bool, ruOnUk: Bool) {
        NWayResolver.siblingPairsUkOnRu = ukOnRu
        NWayResolver.siblingPairsRuOnUk = ruOnUk
    }

    private func resolver(current: String, uk: Set<String>, ru: Set<String>) -> NWayResolver {
        let d = FakeDictionary(["en": [], "uk": uk, "ru": ru])
        d.alphabets = [
            "uk": "абвгдеєжзиіїйклмнопрстуфхцчшщьюя",
            "ru": "абвгдежзийклмнопрстуфхцчшщъыьэюя",
        ]
        return NWayResolver(catalog: Fixture.catalog(current: current), dict: d, exceptions: FakeExceptions())
    }

    private func onRu(_ word: String) -> [TypedKey] { Fixture.keysForCyrillic(word, lang: "ru") }
    private func onUk(_ word: String) -> [TypedKey] { Fixture.keysForCyrillic(word, lang: "uk") }

    // MARK: what a kept word means for the phrase

    func testWithTheRuleOffAWordRealInBothLocksAsBefore() {
        let r = resolver(current: Fixture.ru, uk: ["мені"], ru: ["мены"])
        set(ukOnRu: false, ruOnUk: false)
        XCTAssertEqual(r.keptKind(keys: onRu("мены"), reason: .validInCurrent, shown: "мены", typedLang: "ru"),
                       .locked(lang: "ru"))
        set(ukOnRu: false, ruOnUk: true)   // the other direction's switch does not touch this one
        XCTAssertEqual(r.keptKind(keys: onRu("мены"), reason: .validInCurrent, shown: "мены", typedLang: "ru"),
                       .locked(lang: "ru"))
    }

    func testAWordRealInBothWithDifferentSpellingsIsASiblingPair() {
        let r = resolver(current: Fixture.ru, uk: ["мені"], ru: ["мены"])
        set(ukOnRu: true, ruOnUk: false)
        XCTAssertEqual(r.keptKind(keys: onRu("мены"), reason: .validInCurrent, shown: "мены", typedLang: "ru"),
                       .siblingPair(typed: "ru", other: "uk"))
    }

    func testTheMirrorIsASiblingPairOnlyUnderItsOwnSwitch() {
        let r = resolver(current: Fixture.uk, uk: ["сіном"], ru: ["сыном"])
        set(ukOnRu: true, ruOnUk: false)
        XCTAssertEqual(r.keptKind(keys: onUk("сіном"), reason: .validInCurrent, shown: "сіном", typedLang: "uk"),
                       .locked(lang: "uk"))
        set(ukOnRu: false, ruOnUk: true)
        XCTAssertEqual(r.keptKind(keys: onUk("сіном"), reason: .validInCurrent, shown: "сіном", typedLang: "uk"),
                       .siblingPair(typed: "uk", other: "ru"))
    }

    func testALongWordSpelledTheSameAndRealInBothIsSharedNotEvidence() {
        let r = resolver(current: Fixture.ru, uk: ["ноутбук"], ru: ["ноутбук"])
        set(ukOnRu: true, ruOnUk: true)
        XCTAssertEqual(r.keptKind(keys: onRu("ноутбук"), reason: .validInCurrent, shown: "ноутбук", typedLang: "ru"),
                       .shared(lang: "ru"))
    }

    func testAShortSharedWordSettlesNothingAndStaysNeutral() {
        let r = resolver(current: Fixture.ru, uk: ["так"], ru: ["так"])
        set(ukOnRu: true, ruOnUk: true)
        XCTAssertEqual(r.keptKind(keys: onRu("так"), reason: .validInCurrent, shown: "так", typedLang: "ru"),
                       .neutral)
    }

    func testAWordRealOnlyWhereItWasTypedStillLocks() {
        let r = resolver(current: Fixture.ru, uk: [], ru: ["обломала"])
        set(ukOnRu: true, ruOnUk: true)
        XCTAssertEqual(r.keptKind(keys: onRu("обломала"), reason: .validInCurrent, shown: "обломала", typedLang: "ru"),
                       .locked(lang: "ru"))
    }

    func testASameTextWordRealOnlyInTheSiblingLocksToTheSibling() {
        let r = resolver(current: Fixture.ru, uk: ["прогулянку"], ru: [])
        set(ukOnRu: true, ruOnUk: false)
        XCTAssertEqual(r.keptKind(keys: onRu("прогулянку"), reason: .sameTextUncorroborated,
                                  shown: "прогулянку", typedLang: "ru"), .locked(lang: "uk"))
        set(ukOnRu: false, ruOnUk: false)
        XCTAssertEqual(r.keptKind(keys: onRu("прогулянку"), reason: .sameTextUncorroborated,
                                  shown: "прогулянку", typedLang: "ru"), .neutral)
    }

    func testASiblingOnlyWordOneEditFromATypedWordIsNoEvidence() {
        // A Russian writer's `мого` for `много`: a real Ukrainian word, and Russian holds one a letter away.
        let r = resolver(current: Fixture.ru, uk: ["мого"], ru: ["много"])
        set(ukOnRu: true, ruOnUk: true)
        XCTAssertEqual(r.keptKind(keys: onRu("мого"), reason: .sameTextUncorroborated, shown: "мого", typedLang: "ru"),
                       .neutral)
        NWayResolver.siblingEvidenceSkipsNearMiss = false
        XCTAssertEqual(r.keptKind(keys: onRu("мого"), reason: .sameTextUncorroborated, shown: "мого", typedLang: "ru"),
                       .locked(lang: "uk"))
    }

    func testOtherReasonsKeepTheirKinds() {
        let r = resolver(current: Fixture.ru, uk: [], ru: [])
        XCTAssertEqual(r.keptKind(keys: onRu("мены"), reason: .notAWordAnywhere, shown: "мены", typedLang: "ru"),
                       .unrecognised(lang: "ru"))
        XCTAssertEqual(r.keptKind(keys: onRu("мены"), reason: .looksLikeATypo, shown: "мены", typedLang: "ru"),
                       .neutral)
    }

    // MARK: the correction

    private func key(_ code: UInt16) -> [TypedKey] { [TypedKey(keyCode: code, shift: false, caps: false)] }

    private func tracker(_ renders: [String: String]) -> PhraseTracker {
        PhraseTracker(render: { keys, layoutID in renders["\(keys[0].keyCode):\(layoutID)"] })
    }

    func testTheFieldCaseConvertsThePairWhenThePhraseReadsAsUkrainian() {
        let t = tracker(["3:uk": "мені"])
        t.record(keys: key(1), shownText: "так", spacesAfter: 1, kind: .neutral)
        t.record(keys: key(2), shownText: "обламала", spacesAfter: 1, kind: .locked(lang: "uk"))
        t.record(keys: key(3), shownText: "мены", spacesAfter: 1, kind: .siblingPair(typed: "ru", other: "uk"))
        let c = t.siblingCorrection(toLang: "uk", layoutID: "uk")
        XCTAssertEqual(c?.oldSegment, "мены ")
        XCTAssertEqual(c?.newSegment, "мені ")
        XCTAssertNil(t.siblingCorrection(toLang: "ru", layoutID: "ru"))
    }

    func testAPairTypedBeforeTheEvidenceIsCorrectedWithIt() {
        let t = tracker(["1:uk": "мені"])
        t.record(keys: key(1), shownText: "мены", spacesAfter: 1, kind: .siblingPair(typed: "ru", other: "uk"))
        XCTAssertNil(t.siblingCorrection(toLang: "uk", layoutID: "uk"))
        t.record(keys: key(2), shownText: "прогулянку", spacesAfter: 1, kind: .locked(lang: "uk"))
        XCTAssertEqual(t.siblingCorrection(toLang: "uk", layoutID: "uk")?.newSegment, "мені прогулянку ")
    }

    func testAPhraseWithEvidenceForBothMovesNothing() {
        let t = tracker(["3:uk": "мені", "3:ru": "мены"])
        t.record(keys: key(1), shownText: "да", spacesAfter: 1, kind: .locked(lang: "ru"))
        t.record(keys: key(2), shownText: "прогулянку", spacesAfter: 1, kind: .locked(lang: "uk"))
        t.record(keys: key(3), shownText: "мены", spacesAfter: 1, kind: .siblingPair(typed: "ru", other: "uk"))
        XCTAssertNil(t.siblingCorrection(toLang: "uk", layoutID: "uk"))
        XCTAssertNil(t.siblingCorrection(toLang: "ru", layoutID: "ru"))
    }

    func testAPhraseWithNoEvidenceForTheSiblingMovesNothing() {
        let t = tracker(["2:uk": "мені"])
        t.record(keys: key(1), shownText: "так", spacesAfter: 1, kind: .neutral)
        t.record(keys: key(2), shownText: "мены", spacesAfter: 1, kind: .siblingPair(typed: "ru", other: "uk"))
        XCTAssertNil(t.siblingCorrection(toLang: "uk", layoutID: "uk"))
    }

    func testAConvertedWordCarriesThePairsBeforeIt() {
        let t = tracker(["1:uk": "мені"])
        t.record(keys: key(1), shownText: "мены", spacesAfter: 1, kind: .siblingPair(typed: "ru", other: "uk"))
        XCTAssertNil(t.correction(toLang: "uk", layoutID: "uk"),
                     "without the converted word counted as evidence there is nothing to correct")
        XCTAssertEqual(t.correction(toLang: "uk", layoutID: "uk", currentLocks: true)?.newSegment, "мені ")
    }

    // MARK: the guard

    func testAPairOrASharedWordStillGuardsThePhrase() {
        let t = tracker([:])
        t.record(keys: key(1), shownText: "мой", spacesAfter: 1, kind: .siblingPair(typed: "ru", other: "uk"))
        XCTAssertNil(t.lockedLang)
        XCTAssertEqual(t.guardLang, "ru")
        PhraseTracker.siblingPairsStillProtect = false
        XCTAssertNil(t.guardLang)

        PhraseTracker.siblingPairsStillProtect = true
        let s = tracker([:])
        s.record(keys: key(1), shownText: "ноутбук", spacesAfter: 1, kind: .shared(lang: "ru"))
        XCTAssertEqual(s.guardLang, "ru")
        XCTAssertNil(s.lockedLang, "a shared word is no evidence: corrections and the ambiguity default ignore it")
    }

    func testTheGuardIsTheFirstWordThatWouldHaveLocked() {
        let t = tracker([:])
        t.record(keys: key(1), shownText: "так", spacesAfter: 1, kind: .neutral)
        t.record(keys: key(2), shownText: "околиці", spacesAfter: 1, kind: .siblingPair(typed: "uk", other: "ru"))
        t.record(keys: key(3), shownText: "сегодня", spacesAfter: 1, kind: .locked(lang: "ru"))
        XCTAssertEqual(t.guardLang, "uk")
        XCTAssertEqual(t.lockedLang, "ru")
    }
}
