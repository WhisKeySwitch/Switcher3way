import XCTest
@testable import Switcher3wCore

/// The rules of holding an Enter that ends a word (openspec/changes/archive/2026-12-25-convert-a-word-sent-with-enter).
/// The Enter must reach the application exactly once, first, and never into the middle of a rewrite.
final class HeldEnterTests: XCTestCase {

    private func drain(_ h: inout HeldKeys<String>) -> [String] {
        var out: [String] = []
        while case .deliver(let e) = h.next() { out.append(e) }
        return out
    }

    func testAWordLeftAloneDeliversTheEnterThenTheKeysBehindIt() {
        var h = HeldKeys<String>()
        XCTAssertNotNil(h.holdEnter("enter"))
        XCTAssertTrue(h.offer("enter-up", isOwn: false))
        XCTAssertTrue(h.offer("n", isOwn: false))
        XCTAssertEqual(drain(&h), [], "nothing goes before the word is decided")
        XCTAssertTrue(h.releaseEnter())
        XCTAssertEqual(drain(&h), ["enter", "enter-up", "n"])
        XCTAssertFalse(h.isHolding)
    }

    func testAConvertedWordDeliversTheEnterAfterTheRewrite() {
        var h = HeldKeys<String>()
        _ = h.holdEnter("enter")
        XCTAssertTrue(h.claimEnter())
        _ = h.beginRewrite()
        XCTAssertTrue(h.offer("n", isOwn: false))
        h.releaseEnter()                       // the decision is done; the rewrite is not
        XCTAssertEqual(drain(&h), [], "the Enter must not land inside the rewrite")
        XCTAssertFalse(h.offer("backspace", isOwn: true), "the rewrite's own keys reach the document")
        h.endRewrite()
        XCTAssertEqual(drain(&h), ["enter", "n"])
        XCTAssertFalse(h.isHolding)
    }

    func testTheLimitReleasesAnEnterNobodyDecided() {
        var h = HeldKeys<String>()
        let token = h.holdEnter("enter")!
        XCTAssertTrue(h.expireEnter(token))
        XCTAssertEqual(drain(&h), ["enter"])
        XCTAssertFalse(h.claimEnter(), "once the Enter has gone, the word may not be rewritten")
    }

    func testTheLimitDoesNotCutIntoAClaimedRewrite() {
        var h = HeldKeys<String>()
        let token = h.holdEnter("enter")!
        XCTAssertTrue(h.claimEnter())
        _ = h.beginRewrite()
        XCTAssertFalse(h.expireEnter(token), "a claimed Enter waits for the rewrite and its own limit")
        XCTAssertEqual(drain(&h), [])
    }

    func testAnOldLimitDoesNotReleaseALaterEnter() {
        var h = HeldKeys<String>()
        let first = h.holdEnter("enter-1")!
        h.releaseEnter()
        XCTAssertEqual(drain(&h), ["enter-1"])
        _ = h.holdEnter("enter-2")
        XCTAssertFalse(h.expireEnter(first))
        XCTAssertEqual(drain(&h), [])
    }

    func testAnEnterDuringARewriteIsAnOrdinaryHeldKey() {
        var h = HeldKeys<String>()
        _ = h.beginRewrite()
        XCTAssertNil(h.holdEnter("enter"), "an Enter typed while a rewrite runs is queued with the rest")
        XCTAssertTrue(h.offer("enter", isOwn: false))
        h.endRewrite()
        XCTAssertEqual(drain(&h), ["enter"])
    }

    func testReleasingTwiceDeliversOnce() {
        var h = HeldKeys<String>()
        _ = h.holdEnter("enter")
        XCTAssertTrue(h.releaseEnter())
        XCTAssertFalse(h.releaseEnter())
        XCTAssertEqual(drain(&h), ["enter"])
        XCTAssertEqual(drain(&h), [])
    }
}
