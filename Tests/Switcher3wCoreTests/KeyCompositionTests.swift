import XCTest
@testable import Switcher3wCore

/// Dead keys compose into what the user saw — on fakes for each rule, and against the real Spanish
/// and French layouts through the same `UCKeyTranslate` call production makes.
@MainActor
final class KeyCompositionTests: XCTestCase {

    /// key 1 is a dead acute; key 2 is `a`, which becomes `á` after it; key 3 types nothing.
    private func fake(_ key: TypedKey, _ state: inout UInt32) -> String? {
        switch key.keyCode {
        case 1: if state != 0 { state = 0; return "´´" }; state = 1; return ""
        case 2: if state != 0 { state = 0; return "á" }; return "a"
        case 3: return ""
        default: return nil
        }
    }

    private func k(_ codes: UInt16...) -> [TypedKey] { codes.map { TypedKey(keyCode: $0, shift: false, caps: false) } }

    func testADeadKeyComposesWithTheNextKey() {
        XCTAssertEqual(KeyComposition.render(k(2, 1, 2), translate: fake), "aá")
        XCTAssertEqual(KeyComposition.screenLength(k(2, 1, 2), translate: fake), 2, "three keys, two characters on screen")
    }

    func testAPendingDeadKeyIsNotARendering() {
        XCTAssertNil(KeyComposition.render(k(2, 1), translate: fake))
    }

    func testAKeyThatTypesNothingIsNotARendering() {
        XCTAssertNil(KeyComposition.render(k(2, 3), translate: fake))
        XCTAssertNil(KeyComposition.render(k(9), translate: fake), "untranslatable key")
    }

    /// Backspace after `a ´ a` (screen: `aá`) removes the accented letter and both its keys.
    func testBackspaceDropsAWholeComposedCharacter() {
        let length: ([TypedKey]) -> Int? = { KeyComposition.screenLength($0, translate: self.fake) }
        XCTAssertEqual(KeyComposition.afterBackspace(k(2, 1, 2), length: length).map(\.keyCode), [2])
        XCTAssertEqual(KeyComposition.afterBackspace(k(1, 2), length: length), [], "´ then a, then Backspace: empty")
        XCTAssertEqual(KeyComposition.afterBackspace(k(2, 2), length: length).map(\.keyCode), [2])
        XCTAssertEqual(KeyComposition.afterBackspace(k(2, 9), length: length).map(\.keyCode), [2],
                       "unrenderable: one key, as before")
    }

    #if canImport(AppKit)
    func testSpanishEstaRendersAsTyped() throws {
        let id = LanguageCombinationTests.defaultLayout["es"]!
        try XCTSkipUnless(LanguageCombinationTests.layoutData(id) != nil, "Spanish-ISO is not installed")
        let keys = try XCTUnwrap(LanguageCombinationTests.keys(for: "está", on: id))
        XCTAssertEqual(keys.count, 5, "the acute is a dead key: five keys for four letters")
        let data = try XCTUnwrap(LanguageCombinationTests.layoutData(id))
        XCTAssertEqual(KeyComposition.screenLength(keys) { key, state in
            LanguageCombinationTests.translate(data, key.keyCode, shift: key.shift, dead: &state, noDeadKeys: false)
        }, 4, "the erase count for está is four characters, not five keys")
        XCTAssertEqual(LanguageCombinationTests.render(keys, on: id), "está")
        XCTAssertEqual(LanguageCombinationTests.render(Array(keys.prefix(3)), on: id), "est")
        XCTAssertNil(LanguageCombinationTests.render(Array(keys.prefix(4)), on: id), "a lone ´ at the end")
        // The same keys on Russian: every key is a letter there, the dead key included.
        let ru = try XCTUnwrap(LanguageCombinationTests.render(keys, on: LanguageCombinationTests.defaultLayout["ru"]!))
        XCTAssertEqual(ru.count, 5)
    }

    func testFrenchCircumflexComposes() throws {
        let id = LanguageCombinationTests.defaultLayout["fr"]!
        try XCTSkipUnless(LanguageCombinationTests.layoutData(id) != nil, "French is not installed")
        let keys = try XCTUnwrap(LanguageCombinationTests.keys(for: "être", on: id))
        XCTAssertEqual(LanguageCombinationTests.render(keys, on: id), "être")
        XCTAssertEqual(keys.count, 5)
    }
    #endif
}
