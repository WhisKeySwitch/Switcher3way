import XCTest
@testable import Switcher3wCore

/// The letters two sibling layouts type from the same key, і/ы, є/э, ї/ъ, and the typo guard
/// (openspec/changes/guard-sibling-layout-typos).
///
/// A Ukrainian word carrying one of them, typed on the Russian layout, is the only evidence the app
/// gets that a uk/ru writer is on the wrong layout. The guard used to discard it: Russian holds a
/// cognate one substitution away at that very letter (`версыя` beside `версия`). The measurement
/// is in the Windows suite (`PrecisionRecallTests.Sibling_layout_letters`); here the same decisions
/// are asserted on the Swift core.
@MainActor
final class SiblingLayoutTypoTests: XCTestCase {

    private lazy var catalog = Fixture.catalog(current: Fixture.ru)
    private lazy var dict: FakeDictionary = {
        let d = FakeDictionary([
            "en": ["hello"],
            // "крііша" is not a real word; the fixture is a set, and the case it serves only needs
            // a Ukrainian reading for keys whose Russian reading is a doubled letter.
            "uk": ["версія", "договір", "крііша"],
            "ru": ["версия", "договор", "крыша", "программа", "привет"],
        ])
        d.alphabets = [
            "en": "abcdefghijklmnopqrstuvwxyz",
            "uk": "абвгдеєжзиіїйклмнопрстуфхцчшщьюя",
            "ru": "абвгдежзийклмнопрстуфхцчшщъыьэюя",
        ]
        return d
    }()
    private lazy var resolver = NWayResolver(catalog: catalog, dict: dict, exceptions: FakeExceptions())

    /// Keystrokes that produce `word` on the Ukrainian layout: what the user meant.
    private func meaning(_ word: String) -> [TypedKey] { Fixture.keysForCyrillic(word, lang: "uk") }
    /// Keystrokes that produce `word` on the Russian layout: what is on screen.
    private func showing(_ word: String) -> [TypedKey] { Fixture.keysForCyrillic(word, lang: "ru") }

    // The words from the field log that prompted the rule (Windows 0.7.3, December 2026), each
    // logged as "a word one key away — treating it as a typo".
    func testAUkrainianWordOnTheRussianLayoutIsNotReadAsATypoOfItsCognate() {
        for (meant, onScreen) in [("версія", "версыя"), ("договір", "договыр")] {
            XCTAssertEqual(resolver.renderCurrent(keys: meaning(meant)), onScreen)
            guard case .convert(let d) = resolver.evaluate(keys: meaning(meant), capsLock: false) else {
                return XCTFail("\(onScreen) was not converted to \(meant)")
            }
            XCTAssertEqual(d.lang, "uk")
            XCTAssertEqual(d.converted, meant)
        }
    }

    /// A slip that is not at the distinguishing letter is still a slip. `крыыша` is `крыша` with a
    /// doubled letter; that its keys also read as something Ukrainian does not change that.
    func testARealTypoIsStillKeptEvenWhenTheWordHoldsADistinguishingLetter() {
        guard case .keep(let reason) = resolver.evaluate(keys: showing("крыыша"), capsLock: false) else {
            return XCTFail("a doubled letter in a Russian word was handed to Ukrainian")
        }
        XCTAssertEqual(reason, .looksLikeATypo)
    }

    func testTheGuardSkipsOnlyASubstitutionAtANamedPosition() {
        XCTAssertTrue(TypoGuard.nearMiss("версыя", lang: "ru", dict: dict))
        let skipped = TypoGuard.nearMiss("версыя", lang: "ru", dict: dict) { $0 == 4 }
        XCTAssertFalse(skipped.found)
        XCTAssertTrue(skipped.onlyAtSkipped, "the rule, and nothing else, let this through")
        // Another position does not excuse it.
        XCTAssertTrue(TypoGuard.nearMiss("версыя", lang: "ru", dict: dict) { $0 == 0 }.found)
        // A dropped letter and a swap are found whatever is skipped.
        XCTAssertTrue(TypoGuard.nearMiss("програма", lang: "ru", dict: dict) { _ in true }.found)
        XCTAssertTrue(TypoGuard.nearMiss("привте", lang: "ru", dict: dict) { _ in true }.found)
        // Nothing near at all: neither flag.
        let none = TypoGuard.nearMiss("щщщщщщ", lang: "ru", dict: dict) { _ in true }
        XCTAssertFalse(none.found)
        XCTAssertFalse(none.onlyAtSkipped)
    }

    func testPositionsAreNamedOnlyForOneWinnerOfTheSameScript() {
        func winner(_ lang: String, _ text: String) -> NWayResolver.Winner {
            NWayResolver.Winner(lang: lang, layoutID: lang, converted: text)
        }
        let positions = NWayResolver.siblingLayoutPositions("версыя", winners: [winner("uk", "версія")])
        XCTAssertEqual((0..<6).filter { positions?($0) == true }, [4])
        // English against Cyrillic: the guard runs in full.
        XCTAssertNil(NWayResolver.siblingLayoutPositions("руддщ", winners: [winner("en", "hello")]))
        // Two winners is the uk/ru ambiguity, decided elsewhere.
        XCTAssertNil(NWayResolver.siblingLayoutPositions("версыя",
                                                         winners: [winner("uk", "версія"), winner("bg", "версия")]))
        // Cores of different length cannot be compared position by position.
        XCTAssertNil(NWayResolver.siblingLayoutPositions("версыя", winners: [winner("uk", "версі")]))
    }
}
