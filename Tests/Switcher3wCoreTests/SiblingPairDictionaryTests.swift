// Touches the real system dictionary, so it is guarded like DictionaryQualityTests.
#if canImport(AppKit)
import AppKit
import XCTest
@testable import Switcher3wCore

/// openspec/changes/ukrainian-on-the-russian-layout, task 4.2: the spec's example words, asked of this
/// Mac's NSSpellChecker. The rule was measured on the Windows port's Hunspell dictionaries; it needs
/// these words to be real where it needs them here too, or the Mac app behaves differently from the
/// measurement. Skips when either dictionary is not installed.
@MainActor
final class SiblingPairDictionaryTests: XCTestCase {

    private func valid(_ word: String, _ lang: String) -> Bool {
        let range = NSSpellChecker.shared.checkSpelling(of: word, startingAt: 0, language: lang,
                                                        wrap: false, inSpellDocumentWithTag: 0, wordCount: nil)
        return range.location == NSNotFound
    }

    func testTheExampleWordsAreRealWhereTheRuleNeedsThem() throws {
        let langs = NSSpellChecker.shared.availableLanguages.map { String($0.prefix(2)) }
        guard langs.contains("uk"), langs.contains("ru") else {
            throw XCTSkip("no Ukrainian or Russian spelling dictionary on this machine")
        }
        _ = valid("warmup", "uk"); _ = valid("warmup", "ru")

        // (word, real in Ukrainian, real in Russian), as the spec's scenarios use them.
        let expected: [(String, Bool, Bool)] = [
            ("мені", true, false), ("лісом", true, false), ("прогулянку", true, false),
            // Real Ukrainian, and Hunspell knows it; NSSpellChecker on macOS 27.3 does not (26 December 2026).
            // The field case does not need it: `прогулянку` supplies the Ukrainian evidence a word later.
            ("обламала", false, false), ("сіном", true, false),
            ("мены", false, true), ("лысом", false, true), ("обломала", false, true),
            ("сыном", false, true), ("сегодня", false, true), ("горжусь", false, true),
            ("так", true, true), ("пахло", true, true),
        ]
        var wrong: [String] = []
        for (word, uk, ru) in expected {
            let (u, r) = (valid(word, "uk"), valid(word, "ru"))
            print("SIBLING-DICT \(word): uk=\(u) ru=\(r)")
            if u != uk || r != ru { wrong.append("\(word) uk=\(u) ru=\(r)") }
        }
        XCTAssertTrue(wrong.isEmpty, "NSSpellChecker disagrees with the spec's examples: \(wrong)")
    }
}
#endif
