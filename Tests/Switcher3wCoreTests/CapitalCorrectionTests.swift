import XCTest
@testable import Switcher3wCore

/// Two initial capitals in a word typed in the right layout
/// (openspec/changes/correct-two-initial-capitals).
final class CapitalCorrectionTests: XCTestCase {

    private func decide(_ typed: String, word: Bool = true, caps: Bool = false) -> CapitalCorrection.Verdict {
        CapitalCorrection.decide(typed: typed, isWordOfCurrentLanguage: word, capsLock: caps)
    }

    func testAGreetingTypedWithShiftHeldTooLong() {
        XCTAssertEqual(decide("ВІтаю!"), .correct("Вітаю!"))
        XCTAssertEqual(decide("THanks"), .correct("Thanks"))
        XCTAssertEqual(decide("ПРивет"), .correct("Привет"))
    }

    func testPunctuationAroundTheWordIsKept() {
        XCTAssertEqual(decide("(ВІтаю)"), .correct("(Вітаю)"))
        XCTAssertEqual(decide("ЗДоров'я,"), .correct("Здоров'я,"))
    }

    func testShortWordsAreAbbreviations() {
        for word in ["IDs", "PCs", "МВт", "OSes", "ГГц"] {
            XCTAssertEqual(decide(word), .keep(.tooShort), word)
        }
    }

    func testOtherShapesAreNotThisRulesBusiness() {
        for word in ["HTTPs", "URLs", "MYvarName", "ВІТАЮ", "Вітаю", "вітаю", "ОК", "iPhone", "ВІтАю", "12", ""] {
            XCTAssertEqual(decide(word), .notApplicable, word)
        }
    }

    func testNotAWordIsLeftAlone() {
        XCTAssertEqual(decide("XYzzy", word: false), .keep(.notAWord))
        XCTAssertEqual(decide("ВОлодимир", word: false), .keep(.notAWord))
    }

    func testWordsCorrectlyWrittenWithTwoCapitals() {
        for word in ["ВКонтакте", "ВКонтакті", "ЄСівський", "ЗСушниця", "XEmacs", "HBase",
                     "ЄСівського", "ВКонтакту", "ЗСушниці"] {
            XCTAssertEqual(decide(word), .keep(.writtenThisWay), word)
        }
        // The inflection rule must not swallow ordinary words that share a beginning.
        XCTAssertFalse(TwoCapitalWords.contains("вконтексті"))
        XCTAssertFalse(TwoCapitalWords.contains("вітаю"))
    }

    func testNothingUnderCapsLock() {
        XCTAssertEqual(decide("ВІтаю", caps: true), .keep(.capsLock))
    }

    // MARK: - The two cases that go through a conversion

    func testALayoutOnlyConversionIsRepairedOnlyWhenTheSettingAsksForIt() {
        XCTAssertEqual(SoftGates.repairingShiftSlip("ЗНову", typed: "ЗНову", capsLock: false), "ЗНову")
        XCTAssertEqual(SoftGates.repairingShiftSlip("ЗНову", typed: "ЗНову", capsLock: false,
                                                    evenIfLayoutOnly: true), "Знову")
        XCTAssertEqual(SoftGates.repairingShiftSlip("ЗНову", typed: "ЗНову", capsLock: true,
                                                    evenIfLayoutOnly: true), "ЗНову")
        XCTAssertEqual(SoftGates.repairingShiftSlip("Знову", typed: "Знову", capsLock: false,
                                                    evenIfLayoutOnly: true), "Знову")
    }

    func testARepairSurvivesBeingRenderedAgain() {
        // The keys still carry the Shift, so a phrase correction renders `ВЫтаю`/`ВІтаю` again.
        XCTAssertEqual(SoftGates.keepingRepair("ВЫтаю!", shown: "Вітаю!"), "Вытаю!")
        // Never repaired: stays as typed.
        XCTAssertEqual(SoftGates.keepingRepair("ВЫтаю!", shown: "ВІтаю!"), "ВЫтаю!")
        XCTAssertEqual(SoftGates.keepingRepair("привет", shown: "привіт"), "привет")
        XCTAssertEqual(SoftGates.keepingRepair("IDs", shown: "Шві"), "IDs")
    }

    /// Every entry of the bundled Hunspell dictionaries that is written with two initial capitals
    /// and is long enough for the rule must be on the leave-alone list. The dictionaries live in
    /// the Windows tree; a checkout without them skips.
    func testEveryDictionaryWordOfThisShapeIsOnTheList() throws {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent()
        let dir = root.appendingPathComponent("windows/src/Switcher3way.Dictionaries/dict")
        let files = ((try? FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil)) ?? [])
            .filter { $0.pathExtension == "dic" }
        try XCTSkipIf(files.isEmpty, "no bundled dictionaries in this checkout")
        var found = 0
        for file in files {
            let text = try String(contentsOf: file, encoding: .utf8)
            for line in text.split(separator: "\n") {
                let word = String(line.split(separator: "/", maxSplits: 1).first ?? "")
                    .trimmingCharacters(in: .whitespaces)
                guard word.allSatisfy(\.isLetter), SoftGates.isShiftSlip(word) else { continue }
                found += 1
                XCTAssertTrue(TwoCapitalWords.contains(word), "\(word) in \(file.lastPathComponent) is not on the list")
            }
        }
        print("two-capital words of 5+ letters in the bundled dictionaries: \(found)")
    }
}
