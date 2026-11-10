import XCTest
@testable import Switcher3wCore

/// French and Italian with the Cyrillic languages: the resolver mechanisms the change adds, on
/// fakes. (German and Spanish were measured and declined; they take part on the dictionary alone.) The measured cost per combination lives in `LanguageCombinationTests`.
@MainActor
final class WesternLanguageTests: XCTestCase {

    static let en = "com.apple.keylayout.US"
    static let it = "com.apple.keylayout.Italian-Pro"
    static let itTw = "com.apple.keylayout.Italian"
    static let fr = "com.apple.keylayout.French"
    static let ru = "com.apple.keylayout.RussianWin"

    /// One fake layout from a per-key string: key i types `text[i]`.
    static func layout(_ id: String, _ lang: String, _ text: String) -> FakeLayoutCatalog.FakeLayout {
        var keys: [UInt16: (Character, Character)] = [:]
        for (i, ch) in text.enumerated() { keys[UInt16(i)] = (ch, Character(String(ch).uppercased())) }
        return .init(layout: Layout(id: id, lang: lang), keys: keys)
    }

    func keys(_ n: Int, from start: Int = 0) -> [TypedKey] {
        (start..<(start + n)).map { TypedKey(keyCode: UInt16($0), shift: false, caps: false) }
    }

    // MARK: - Letters do not become digits

    /// `érites` typed on AZERTY: key 0 is `é` there and `2` on US, so US reads `2rites`, whose
    /// letter core is the English `rites`. The typo must not become English with a digit in it.
    func testATypedLetterDoesNotBecomeADigit() {
        let catalog = FakeLayoutCatalog(layouts: [
            Self.layout(Self.fr, "fr", "érites"),
            Self.layout(Self.en, "en", "2rites"),
        ], current: Self.fr)
        let resolver = NWayResolver(catalog: catalog, dict: FakeDictionary(["fr": [], "en": ["rites"]]),
                                    exceptions: FakeExceptions())
        guard case .keep = resolver.evaluate(keys: keys(6), capsLock: false) else {
            return XCTFail("a letter typed on AZERTY must not convert into a digit on US")
        }
    }

    /// The rule is about digits only: a Russian word whose last letter sits on the US `.` key
    /// (`ю`) still converts — punctuation keys are how Cyrillic words reach their own letters.
    func testPunctuationKeysStillConvert() {
        let catalog = FakeLayoutCatalog(layouts: [
            Self.layout(Self.en, "en", "dfkm."),
            Self.layout(Self.ru, "ru", "вальюю"),
        ], current: Self.en)
        let resolver = NWayResolver(catalog: catalog, dict: FakeDictionary(["en": [], "ru": ["валью"]]),
                                    exceptions: FakeExceptions())
        guard case .convert(let d) = resolver.evaluate(keys: keys(5), capsLock: false) else {
            return XCTFail("a letter on the `.` key of US must still convert")
        }
        XCTAssertEqual(d.converted, "валью")
    }

    // MARK: - Latin ties

    /// `рщеуд` typed on Russian is `hotel` on both US and Italian, a word in both: the text is
    /// right either way, so it converts, to the first of the two in input-source order...
    func testSameTextLatinTieConvertsByInputSourceOrder() {
        let words: [String: Set<String>] = ["ru": [], "en": ["hotel"], "it": ["hotel"]]
        for (order, expected) in [([Self.it, Self.en], Self.it), ([Self.en, Self.it], Self.en)] {
            let layouts = order.map { Self.layout($0, $0 == Self.en ? "en" : "it", "hotel") }
                + [Self.layout(Self.ru, "ru", "рщеуд")]
            let resolver = NWayResolver(catalog: FakeLayoutCatalog(layouts: layouts, current: Self.ru),
                                        dict: FakeDictionary(words), exceptions: FakeExceptions())
            guard case .convert(let d) = resolver.evaluate(keys: keys(5), capsLock: false) else {
                return XCTFail("a same-text Latin tie must convert")
            }
            XCTAssertEqual(d.converted, "hotel")
            XCTAssertEqual(d.targetLayoutID, expected)
        }
    }

    /// ...unless the phrase has settled into one of them.
    func testSameTextLatinTieFollowsThePhrase() {
        let layouts = [Self.layout(Self.en, "en", "hotel"), Self.layout(Self.it, "it", "hotel"),
                       Self.layout(Self.ru, "ru", "рщеуд")]
        let resolver = NWayResolver(catalog: FakeLayoutCatalog(layouts: layouts, current: Self.ru),
                                    dict: FakeDictionary(["ru": [], "en": ["hotel"], "it": ["hotel"]]),
                                    exceptions: FakeExceptions())
        guard case .convert(let d) = resolver.evaluate(keys: keys(5), capsLock: false, phraseLang: "it") else {
            return XCTFail("expected a conversion")
        }
        XCTAssertEqual(d.targetLayoutID, Self.it)
    }

    /// The Italian typewriter layout swaps z and w, so the same keys read differently on US and on
    /// it. Two different words, both valid (the fake dictionary says so), no phrase: a coin toss
    /// between texts, so it stays ambiguous and keeps.
    func testDifferentTextLatinTieKeeps() {
        let layouts = [Self.layout(Self.en, "en", "zona"), Self.layout(Self.itTw, "it", "wona"),
                       Self.layout(Self.ru, "ru", "ящтф")]
        let resolver = NWayResolver(catalog: FakeLayoutCatalog(layouts: layouts, current: Self.ru),
                                    dict: FakeDictionary(["ru": [], "en": ["zona"], "it": ["wona"]]),
                                    exceptions: FakeExceptions())
        guard case .ambiguous(_, let winners) = resolver.evaluate(keys: keys(4), capsLock: false) else {
            return XCTFail("a different-text Latin tie must stay ambiguous")
        }
        XCTAssertNil(NWayResolver.resolveAmbiguity(winners: winners, lockedLang: nil, preference: "uk"),
                     "the Cyrillic preference does not settle a Latin tie")
    }

    /// Italian typed on the US layout, inside a phrase that reads as Italian: same text, so the
    /// layout stays on US. Moving between two Latin layouts that type the same letters is not a
    /// correction.
    func testItalianOnTheUSLayoutStaysOnUS() {
        let layouts = [Self.layout(Self.en, "en", "casa"), Self.layout(Self.it, "it", "casa")]
        let resolver = NWayResolver(catalog: FakeLayoutCatalog(layouts: layouts, current: Self.en),
                                    dict: FakeDictionary(["en": [], "it": ["casa"]]), exceptions: FakeExceptions())
        guard case .keep(.sameTextUncorroborated) = resolver.evaluate(keys: keys(4), capsLock: false, phraseLang: "it") else {
            return XCTFail("a same-text Latin winner must not move the layout")
        }
    }

    // MARK: - Elision

    func testElisionIsJudgedPerLanguage() {
        let real: [String: [String]] = [
            "fr": ["l'eau", "c'est", "qu'il", "jusqu'à", "j'ai", "n'a", "aujourd'hui", "quelqu'un"],
            "it": ["dell'anno", "un'altra", "c'è", "l'ombrello", "com'è", "anch'io", "quest'anno"],
        ]
        for (lang, words) in real { for w in words { XCTAssertTrue(Contractions.admits(w, lang: lang), "\(lang) \(w)") } }
        let junk: [String: [String]] = [
            "fr": ["fr'd", "w'go", "me''e", "l'"],
            "it": ["fr'd", "w'go", "lo'ro"],
        ]
        for (lang, words) in junk { for w in words { XCTAssertFalse(Contractions.admits(w, lang: lang), "\(lang) \(w)") } }
        XCTAssertTrue(Contractions.admits("п'ять", lang: "uk"))
        XCTAssertTrue(Contractions.admits("fr'd", lang: "de"), "a declined language is not judged")
        XCTAssertTrue(Contractions.admits("don't", lang: "en"))
    }

    // MARK: - Roman-numeral letters and hyphens

    func testRomanNumeralLettersAreNotBelievedAlone() {
        for (w, lang) in [("mdxd", "fr"), ("iicm", "fr"), ("dmxl", "en"), ("xvii", "it")] {
            XCTAssertFalse(RomanLetters.admits(w, lang: lang), "\(lang) \(w)")
        }
        for (w, lang) in [("civil", "en"), ("vivid", "en"), ("mille", "fr"), ("vivi", "it")] {
            XCTAssertTrue(RomanLetters.admits(w, lang: lang), "\(lang) \(w)")
        }
        XCTAssertTrue(RomanLetters.admits("ссім", lang: "uk"), "Cyrillic is not judged")
        XCTAssertTrue(RomanLetters.admits("mdxd", lang: "es"), "a language without a profile is not judged")
        XCTAssertTrue(RomanLetters.admits("mix", lang: "en"), "under four letters ShortWords decides")
    }

    /// A Bulgarian letter on the key where Italian types `-`: `ебше` must not become `e-te`.
    func testATypedLetterDoesNotBecomeAHyphen() {
        let bg = "com.apple.keylayout.Bulgarian"
        let catalog = FakeLayoutCatalog(layouts: [
            Self.layout(bg, "bg", "ебше"),
            Self.layout(Self.it, "it", "e-te"),
        ], current: bg)
        let resolver = NWayResolver(catalog: catalog, dict: FakeDictionary(["bg": [], "it": ["e-te"]]),
                                    exceptions: FakeExceptions())
        guard case .keep = resolver.evaluate(keys: keys(4), capsLock: false) else {
            return XCTFail("a letter typed on BDS must not become a hyphen on Italian")
        }
    }
}
