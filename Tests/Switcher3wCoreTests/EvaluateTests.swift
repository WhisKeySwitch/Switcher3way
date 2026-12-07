import XCTest
@testable import Switcher3wCore

/// The N-way decision itself: keep / convert / ambiguous, plus the two explicit user overrides.
@MainActor
final class EvaluateTests: XCTestCase {

    // Lazily built rather than assembled in `setUp`: XCTest creates a fresh instance per test
    // method, so these are already per-test state, and `setUp` is nonisolated while all of this
    // is main-actor bound.
    private lazy var catalog = Fixture.catalog(current: Fixture.en)
    private lazy var dict = FakeDictionary([
        "en": ["hello", "the", "cat"],
        "uk": ["привіт", "добре", "але", "місто", "город"],
        "ru": ["привет", "добре", "хорошо", "город"],
    ])
    private lazy var exceptions = FakeExceptions()
    private lazy var resolver = NWayResolver(catalog: catalog, dict: dict, exceptions: exceptions)

    /// A pristine catalog kept aside for `latinFor`, so a test that deliberately breaks rendering
    /// on `catalog` can still express which keystrokes it means.
    private lazy var reference = Fixture.catalog(current: Fixture.en)

    /// Typing "ghbdsn" on the US layout is "привіт"… only in the sense that the keystrokes were
    /// meant for a Cyrillic layout. Here we use the fixture's own correspondence.
    private func outcome(_ latin: String, caps: Bool = false) -> NWayResolver.Outcome {
        resolver.evaluate(keys: Fixture.keys(latin, caps: caps), capsLock: caps)
    }

    func testKeepsAWordValidInTheCurrentLanguage() {
        // "hello" is a real English word and English is active → nothing to fix.
        guard case .keep = outcome("hello") else {
            return XCTFail("a valid current-language word must be kept")
        }
    }

    func testConvertsAWordValidInExactlyOneOtherLanguage() {
        // The keystrokes for "місто" typed while US is active.
        let latin = latinFor("місто", lang: "uk")
        guard case .convert(let d) = outcome(latin) else {
            return XCTFail("expected a conversion, got \(outcome(latin))")
        }
        XCTAssertEqual(d.lang, "uk")
        XCTAssertEqual(d.converted, "місто")
        XCTAssertEqual(d.targetLayoutID, Fixture.uk)
    }

    func testConvertsAWordBegunWithTwoCapitalsAndRepairsTheSecond() {
        // Shift held one letter too long: `VScnj` on US is `МІсто`. It used to be vetoed as
        // camelCase and reported as "not a word in any installed language".
        let latin = latinFor("місто", lang: "uk")
        let slip = latin.prefix(2).uppercased() + latin.dropFirst(2)
        guard case .convert(let d) = outcome(slip) else {
            return XCTFail("expected a conversion, got \(outcome(slip))")
        }
        XCTAssertEqual(d.lang, "uk")
        XCTAssertEqual(d.converted, "Місто")
    }

    func testReportsAmbiguityWhenTwoLanguagesValidate() {
        // "добре" is in both the uk and ru word sets — the resolver must not pick for itself.
        let latin = latinFor("добре", lang: "uk")
        guard case .ambiguous(_, let winners) = outcome(latin) else {
            return XCTFail("expected ambiguity, got \(outcome(latin))")
        }
        XCTAssertEqual(Set(winners.map(\.lang)), ["uk", "ru"])
    }

    // MARK: - what the caller may lean on

    func testOnlyAWordOfFourLettersSettlesThePhrase() {
        // "e", "wt", "10" all come back "valid in the current language" from a real dictionary and
        // used to lock the phrase to it; then четыре- and five-letter words were refused as
        // disagreeing. From four letters the evidence is real.
        for weak in ["e", "wt", "так", "10", "..", "(ok)"] {
            XCTAssertFalse(NWayResolver.settlesPhrase(weak), weak)
        }
        for real in ["добре", "hello", "(місто)", "Wort!"] {
            XCTAssertTrue(NWayResolver.settlesPhrase(real), real)
        }
    }

    func testAmbiguityFollowsTheLockOnlyWhenTheLockIsACandidate() {
        let uk = NWayResolver.Winner(lang: "uk", layoutID: Fixture.uk, converted: "печально")
        let ru = NWayResolver.Winner(lang: "ru", layoutID: Fixture.ru, converted: "печально")
        // Locked to ru: the lock decides, over a uk preference.
        let byLock = NWayResolver.resolveAmbiguity(winners: [uk, ru], lockedLang: "ru", preference: "uk")
        XCTAssertEqual(byLock?.winner.lang, "ru"); XCTAssertEqual(byLock?.byLock, true)
        // Locked to en — not a candidate: the preference decides, as if there were no lock.
        let byPref = NWayResolver.resolveAmbiguity(winners: [uk, ru], lockedLang: "en", preference: "uk")
        XCTAssertEqual(byPref?.winner.lang, "uk"); XCTAssertEqual(byPref?.byLock, false)
        // No lock: preference.
        XCTAssertEqual(NWayResolver.resolveAmbiguity(winners: [uk, ru], lockedLang: nil, preference: "ru")?.winner.lang, "ru")
        // Preference off: nothing chooses, even with an irrelevant lock.
        XCTAssertNil(NWayResolver.resolveAmbiguity(winners: [uk, ru], lockedLang: "en", preference: "off"))
    }

    func testKeepsWhenNoLanguageValidates() {
        guard case .keep = outcome("qwzx") else {
            return XCTFail("gibberish must be left alone")
        }
    }

    func testKeepsWhenTheWordFailsTheSoftGates() {
        // Single letter: valid in some language, but hopelessly ambiguous — never converted.
        guard case .keep = outcome(latinFor("я", lang: "uk")) else {
            return XCTFail("a single letter must never convert")
        }
    }

    func testAlwaysConvertOverridesTheDictionary() {
        // "місто" is a uk word; make the current-language render valid too so the normal path would
        // keep it, then prove the explicit override still converts. Deliberately a long word: under
        // four letters a dictionary hit no longer stands on its own (see `ShortWords`), so a short
        // one could not set up the precondition this test needs.
        let latin = latinFor("місто", lang: "uk")
        dict.words["en"]?.insert(latin)
        guard case .keep = outcome(latin) else {
            return XCTFail("precondition: this must be kept without the override")
        }
        exceptions.always.insert("місто")
        guard case .convert(let d) = outcome(latin) else {
            return XCTFail("always-convert must override a valid current-language word")
        }
        XCTAssertEqual(d.converted, "місто")
    }

    func testAlwaysConvertMatchesTheConvertedForm() {
        // The list holds the INTENDED result, not the mistyped form — otherwise a correctly typed
        // word would be converted back and forth.
        let latin = latinFor("місто", lang: "uk")
        exceptions.always.insert(latin)          // the typed (wrong) form
        guard case .convert(let d) = outcome(latin) else {
            return XCTFail("this converts on its own merits anyway")
        }
        XCTAssertEqual(d.converted, "місто", "matching must be on the target form")
    }

    func testSkipsLanguagesWithoutADictionary() {
        // With no uk dictionary installed, a uk-only word has no candidate to win with.
        dict.unavailable.insert("uk")
        guard case .keep = outcome(latinFor("місто", lang: "uk")) else {
            return XCTFail("a language without a dictionary cannot win")
        }
    }

    func testKeepsWhenTheCurrentLayoutIsNotResolvable() {
        catalog.current = "com.apple.keylayout.Nonexistent"
        guard case .keep = outcome("hello") else {
            return XCTFail("an unresolvable current layout must be a no-op, not a guess")
        }
    }

    func testKeepsWhenTheCurrentLayoutCannotRender() {
        catalog.unrenderable.insert(Fixture.en)
        guard case .keep = outcome(latinFor("місто", lang: "uk")) else {
            return XCTFail("without a current-layout render there is no original text to replace")
        }
    }

    func testEmptyInputIsKept() {
        guard case .keep = resolver.evaluate(keys: [], capsLock: false) else {
            return XCTFail("empty input must be a no-op")
        }
    }

    func testCapsLockWordStillConverts() {
        // Under Caps Lock the render is uppercase; the dictionary check is case-insensitive.
        let latin = latinFor("місто", lang: "uk")
        guard case .convert(let d) = outcome(latin, caps: true) else {
            return XCTFail("Caps Lock must not defeat detection")
        }
        XCTAssertEqual(d.converted, "МІСТО")
    }

    func testPunctuationAttachedToAWordStillConverts() {
        // Validation runs on the letter CORE, so a trailing "!" must not hide an otherwise-valid
        // word — while the whole token is still re-rendered in the target layout.
        var keys = Fixture.keys(latinFor("місто", lang: "uk"))
        keys.append(TypedKey(keyCode: 18, shift: true, caps: false))   // "!" in every layout
        guard case .convert(let d) = resolver.evaluate(keys: keys, capsLock: false) else {
            return XCTFail("a trailing '!' must not hide a valid word")
        }
        XCTAssertEqual(d.converted, "місто!")
    }

    func testPunctuationKeysThatAreLettersOnCyrillicDoNotConvert() {
        // The "," key is "б" on the Cyrillic layouts, so those keystrokes render as "містоб" —
        // not a word, correctly left alone. This is the counterpart to the case above and the
        // reason letter-core trimming cannot simply strip every non-letter from the render.
        let latin = latinFor("місто", lang: "uk") + ","
        guard case .keep = outcome(latin) else {
            return XCTFail("'містоб' is not a word and must be kept")
        }
    }

    // MARK: - helper

    /// The Latin string whose keystrokes render as `word` in `lang` — i.e. what the user actually
    /// pressed while the wrong layout was active.
    private func latinFor(_ word: String, lang: String) -> String {
        let target = lang == "uk" ? Fixture.uk : Fixture.ru
        let alphabet = Fixture.keys("abcdefghijklmnopqrstuvwxyz',;,.[]")
        var out = ""
        for ch in word {
            for k in alphabet where reference.render([k], layoutID: target) == String(ch) {
                out.append(reference.render([k], layoutID: Fixture.en) ?? "")
                break
            }
        }
        return out
    }
}
