import XCTest
@testable import Switcher3wCore

/// The manual trigger's candidate plan. Unlike the auto path this is an EXPLICIT user action, so
/// it offers every layout that renders differently — but it still puts the answer auto-fix would
/// have given first, so one tap is usually enough.
@MainActor
final class ManualPlanTests: XCTestCase {

    private lazy var catalog = Fixture.catalog(current: Fixture.en)
    private lazy var dict = FakeDictionary([
        "en": ["hello"],
        // "город" is valid in BOTH: a vegetable garden in Ukrainian, a city in Russian — the
        // everyday shape of uk/ru ambiguity, and what the preference tests use.
        // "добре" is also in both, but lopsidedly: in Ukrainian it is the ordinary adverb, while
        // Russian accepts it only as the prepositional of «добро» («о добре»). Apple's ru
        // dictionary does agree (checked), so it is a legitimate ambiguity fixture — just not an
        // illustration of a word a Russian speaker would ever mean.
        "uk": ["привіт", "добре", "місто", "город"],
        "ru": ["привет", "добре", "город", "хорошо"],
    ])
    private lazy var exceptions = FakeExceptions()
    private lazy var resolver = NWayResolver(catalog: catalog, dict: dict, exceptions: exceptions)
    private lazy var reference = Fixture.catalog(current: Fixture.en)

    private func plan(_ latin: String, ambiguousLang: String = "uk", caps: Bool = false)
        -> (original: String, originalLayoutID: String, candidates: [NWayResolver.ManualCandidate])? {
        resolver.manualPlan(keys: Fixture.keys(latin, caps: caps), capsLock: caps,
                            ambiguousLang: ambiguousLang)
    }

    func testOffersEveryLayoutThatRendersDifferently() {
        // uk and ru render these keystrokes differently from en and from each other ("і" vs "ы").
        guard let p = plan(latinFor("місто", lang: "uk")) else { return XCTFail("expected a plan") }
        XCTAssertEqual(Set(p.candidates.map(\.targetLayoutID)), [Fixture.uk, Fixture.ru])
        XCTAssertEqual(p.originalLayoutID, Fixture.en)
    }

    func testTheFirstTapRepairsAShiftSlipLikeAutoFixWould() {
        let latin = latinFor("місто", lang: "uk")
        let slip = latin.prefix(2).uppercased() + latin.dropFirst(2)
        guard let p = plan(slip) else { return XCTFail("expected a plan") }
        XCTAssertEqual(p.candidates.first?.targetLayoutID, Fixture.uk)
        XCTAssertEqual(p.candidates.first?.converted, "Місто")
        XCTAssertEqual(p.candidates.map(\.targetLayoutID).count, Set(p.candidates.map(\.targetLayoutID)).count,
                       "each layout once")
    }

    func testConvertsEvenWhenAutoWouldDecline() {
        // "hello" is a valid English word — auto keeps it, but an explicit trigger still cycles.
        guard let p = plan("hello") else {
            return XCTFail("the trigger must act even where auto declines")
        }
        XCTAssertFalse(p.candidates.isEmpty)
    }

    func testDictionaryWinnerIsOfferedFirst() {
        // "місто" is uk-only, so one tap should land on Ukrainian rather than the OS order.
        guard let p = plan(latinFor("місто", lang: "uk")) else { return XCTFail("expected a plan") }
        XCTAssertEqual(p.candidates.first?.targetLayoutID, Fixture.uk)
        XCTAssertEqual(p.candidates.first?.converted, "місто")
    }

    func testAmbiguousWordFollowsThePreference() {
        // An "ambiguous" word is by definition one whose render is valid in both uk and ru — which
        // means the two layouts render it identically. They are still two separate steps (dedup is
        // per language), and the preference decides which one comes FIRST, so a single tap gives
        // the same answer auto-fix would.
        for (preference, expected) in [("uk", Fixture.uk), ("ru", Fixture.ru)] {
            guard let p = plan(latinFor("добре", lang: "uk"), ambiguousLang: preference) else {
                return XCTFail("expected a plan")
            }
            XCTAssertEqual(p.candidates.first?.targetLayoutID, expected,
                           "preference '\(preference)' must lead")
            XCTAssertEqual(p.candidates.first?.converted, "добре", "the text is the same either way")
            XCTAssertEqual(p.candidates.count, 2,
                           "both languages remain reachable by tapping again")
        }
    }

    func testAmbiguityPreferenceOffFallsBackToRotationOrder() {
        // "Do not convert" means "leave ambiguous words alone" for auto-fix. The trigger converts
        // them by design (explicit request), so here it reads as "no preference between uk and ru"
        // and the rotation order stands — unchanged behavior.
        guard let p = plan(latinFor("добре", lang: "uk"), ambiguousLang: "off") else {
            return XCTFail("expected a plan")
        }
        XCTAssertEqual(p.candidates.first?.targetLayoutID, Fixture.uk,
                       "uk follows en in the fixture's rotation order")
    }

    func testPreferenceCannotDragAWordIntoALanguageThatDoesNotValidateIt() {
        // "місто" is Ukrainian only. A preference of ru must not pull it into the Russian layout —
        // the preference only chooses AMONG the languages that actually validate the render.
        guard let p = plan(latinFor("місто", lang: "uk"), ambiguousLang: "ru") else {
            return XCTFail("expected a plan")
        }
        XCTAssertEqual(p.candidates.first?.targetLayoutID, Fixture.uk)
        XCTAssertEqual(p.candidates.first?.converted, "місто")
    }

    func testNoDictionaryEvidenceLeavesRotationOrder() {
        // Gibberish: no language validates it, so nothing is promoted and the cycle is whatever
        // rotation order gives — unchanged behavior.
        guard let p = plan("qwzx") else { return XCTFail("expected a plan") }
        XCTAssertEqual(p.candidates.first?.targetLayoutID, Fixture.uk)
    }

    func testPreferencePromotesWhenBothLayoutsRenderDifferently() {
        // Where the two renders DO differ, both are real candidates and the preference decides.
        // "місто"/"мысто" differ on the і/ы key, so this exercises the promotion the case above
        // cannot reach.
        dict.words["ru"]?.insert("мисто")
        let latin = latinFor("місто", lang: "uk")
        guard let uk = plan(latin, ambiguousLang: "uk") else { return XCTFail("expected a plan") }
        XCTAssertEqual(uk.candidates.first?.targetLayoutID, Fixture.uk)
        XCTAssertEqual(uk.candidates.count, 2, "differing renders stay separate candidates")
    }

    func testCollapsedRenderCarriesTheDictionaryWinnersLayout() {
        // "хорошо" is Russian only (Ukrainian says добре/гарно) and contains no letter the two
        // layouts place differently (no і/ї/є/ы/э/ъ), so uk and ru render it identically and the
        // dedup keeps only the first in rotation order. The surviving candidate must nonetheless
        // carry the RUSSIAN layout — otherwise the trigger produces the right word and leaves the
        // user typing Ukrainian, which is what it used to do for any word of shared letters.
        //
        // Independent of the ambiguity preference: this word has one winner, not two.
        for preference in ["uk", "ru", "off"] {
            guard let p = plan(latinFor("хорошо", lang: "ru"), ambiguousLang: preference) else {
                return XCTFail("expected a plan")
            }
            XCTAssertEqual(p.candidates.first?.converted, "хорошо")
            XCTAssertEqual(p.candidates.first?.targetLayoutID, Fixture.ru,
                           "the dictionary winner leads, whatever the rotation order")
        }
    }

    func testTheWinnerIsNeverListedTwice() {
        // Promoting the winner used to match it into the list by rendered TEXT alone. For a word
        // built from letters uk and ru place identically both layouts are in the list with the same
        // text, so the match landed on the other language: it was removed and the winner inserted,
        // leaving the winner's layout listed twice and the other language gone from the cycle. On
        // screen that is an ⌥ tap that changes nothing and a language that cannot be reached at all
        // — and on the auto path, where the seeding filters the decision's layout out, it collapsed
        // the whole cycle to a single step. A field log caught it as `RussianWin→RussianWin`.
        //
        // Both routes to a winner are covered: the dictionary ("хорошо", Russian only) and the
        // ambiguity preference ("город" — a city in Russian, a vegetable garden in Ukrainian, so
        // either preference is a real answer rather than a technicality).
        let cases: [(String, String, String)] = [
            (latinFor("хорошо", lang: "ru"), "uk", Fixture.ru),
            (latinFor("хорошо", lang: "ru"), "ru", Fixture.ru),
            (latinFor("город", lang: "ru"), "uk", Fixture.uk),
            (latinFor("город", lang: "ru"), "ru", Fixture.ru),
        ]
        for (latin, preference, expectedFirst) in cases {
            guard let p = plan(latin, ambiguousLang: preference) else {
                return XCTFail("expected a plan")
            }
            let ids = p.candidates.map(\.targetLayoutID)
            XCTAssertEqual(Set(ids).count, ids.count,
                           "every step must be a different layout (preference '\(preference)')")
            XCTAssertEqual(Set(ids), [Fixture.uk, Fixture.ru],
                           "and both languages stay reachable (preference '\(preference)')")
            XCTAssertEqual(p.candidates.first?.targetLayoutID, expectedFirst,
                           "the winner still leads (preference '\(preference)')")
        }
    }

    func testNoPlanForRemoteForwardedCharacters() {
        // keyCode 0 + a character: every layout renders the same, so cycling is meaningless.
        let keys = [TypedKey(keyCode: 0, shift: false, caps: false, char: "a")]
        XCTAssertNil(resolver.manualPlan(keys: keys, capsLock: false, ambiguousLang: "uk"))
    }

    func testNoPlanForEmptyInput() {
        XCTAssertNil(resolver.manualPlan(keys: [], capsLock: false, ambiguousLang: "uk"))
    }

    // MARK: Steps that change nothing on screen go last

    /// The Ukrainian layout active, Russian next in the input-source order, English after it.
    private func planOnUkrainian(_ latin: String, ambiguousLang: String = "uk")
        -> [NWayResolver.ManualCandidate]? {
        let onUk = Fixture.catalog(current: Fixture.uk)
        let r = NWayResolver(catalog: onUk, dict: dict, exceptions: exceptions)
        return r.manualPlan(keys: Fixture.keys(latin), capsLock: false,
                            ambiguousLang: ambiguousLang)?.candidates
    }

    func testAStepThatShowsTheSameTextFollowsOneThatChangesIt() {
        // The field case: a token no dictionary knows, typed on Ukrainian. Russian renders it
        // letter for letter the same, so offering it first spent a tap on nothing visible.
        let keys = latinFor("пк", lang: "uk")
        guard let c = planOnUkrainian(keys) else { return XCTFail("expected a plan") }
        XCTAssertEqual(c.map(\.targetLayoutID), [Fixture.en, Fixture.ru],
                       "English changes the screen and leads; Russian stays reachable")
        XCTAssertEqual(c.last?.converted, "пк")
    }

    func testASameTextStepTheEvidencePointsAtStillLeads() {
        // "хорошо" is Russian only and reads the same on the Ukrainian layout: the tap is a
        // layout switch, and that is the answer.
        guard let c = planOnUkrainian(latinFor("хорошо", lang: "ru")) else {
            return XCTFail("expected a plan")
        }
        XCTAssertEqual(c.first?.targetLayoutID, Fixture.ru)
        XCTAssertEqual(c.first?.converted, "хорошо")
        XCTAssertEqual(c.count, 2)
    }

    func testVisibleChangesFirstKeepsTheOrderWithinEachGroup() {
        let steps = ["same", "b", "same", "c", "d"]
        XCTAssertEqual(NWayResolver.visibleChangesFirst(steps, onScreen: "same") { $0 },
                       ["b", "c", "d", "same", "same"])
        XCTAssertEqual(NWayResolver.visibleChangesFirst(steps, onScreen: "Same") { $0 }, steps,
                       "a difference in case is a visible change")
    }

    // MARK: The winning decision is logged

    func testAnOrdinaryWinWritesOneLineWithTheRenderings() {
        let lines = LogCapture()
        CoreLog.install { lines.add($0) }
        defer { CoreLog.install { _ in } }
        let outcome = resolver.evaluate(keys: Fixture.keys(latinFor("привіт", lang: "uk")),
                                        capsLock: false)
        guard case .convert = outcome else { return XCTFail("expected a conversion, got \(outcome)") }
        let nway = lines.all.filter { $0.hasPrefix("nway:") }
        XCTAssertEqual(nway.count, 1, "\(nway)")
        XCTAssertTrue(nway.first?.hasPrefix("nway: win → uk [") ?? false, "\(nway)")
        XCTAssertTrue(nway.first?.contains("привіт") ?? false, "\(nway)")
    }

    func testNoPlanWhenOnlyOneLayoutIsInstalled() {
        let single = Fixture.catalog(current: Fixture.en, langs: ["en"])
        let r = NWayResolver(catalog: single, dict: dict, exceptions: exceptions)
        XCTAssertNil(r.manualPlan(keys: Fixture.keys("hello"), capsLock: false, ambiguousLang: "uk"))
    }

    func testSameTextInTwoLanguagesStaysTwoSteps() {
        // "город" renders identically in uk and ru (no і/ы in it) — and is a real word in both, a
        // vegetable garden vs a city. Both must remain reachable: collapsing them by text alone is
        // what used to make one of the two languages unreachable from the trigger.
        guard let p = plan(latinFor("город", lang: "ru")) else { return XCTFail("expected a plan") }
        XCTAssertEqual(Set(p.candidates.map(\.targetLayoutID)), [Fixture.uk, Fixture.ru])
        XCTAssertTrue(p.candidates.allSatisfy { $0.converted == "город" })
    }

    func testDuplicateLayoutsOfTheSameLanguageStillCollapse() {
        // Two Russian layouts render identically and mean the same thing — offering both would be
        // a step with nothing to distinguish it. Only cross-language duplicates survive dedup.
        let withTwoRussian = Fixture.catalog(current: Fixture.en, langs: ["en", "uk", "ru", "ru2"])
        let r = NWayResolver(catalog: withTwoRussian, dict: dict, exceptions: exceptions)
        guard let p = r.manualPlan(keys: Fixture.keys(latinFor("город", lang: "ru")),
                                   capsLock: false, ambiguousLang: "uk") else {
            return XCTFail("expected a plan")
        }
        XCTAssertEqual(p.candidates.filter { $0.targetLayoutID == Fixture.ru2 }.count, 0,
                       "the second Russian layout duplicates the first and must not be a step")
        XCTAssertEqual(p.candidates.count, 2, "uk and ru only")
    }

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

/// Collects what the core logs during one test.
private final class LogCapture: @unchecked Sendable {
    private let lock = NSLock()
    private var lines: [String] = []
    func add(_ line: String) { lock.lock(); lines.append(line); lock.unlock() }
    var all: [String] { lock.lock(); defer { lock.unlock() }; return lines }
}
