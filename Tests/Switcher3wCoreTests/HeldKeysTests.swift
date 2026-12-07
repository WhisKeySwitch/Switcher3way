import XCTest
@testable import Switcher3wCore

/// The rules of holding keys during a rewrite (openspec/changes/hold-keys-during-rewrite).
final class HeldKeysTests: XCTestCase {

    private func drain(_ h: inout HeldKeys<String>) -> [String] {
        var out: [String] = []
        while case .deliver(let e) = h.next() { out.append(e) }
        return out
    }

    func testNothingIsHeldOutsideARewrite() {
        var h = HeldKeys<String>()
        XCTAssertFalse(h.offer("a", isOwn: false))
        XCTAssertEqual(h.pending, 0)
    }

    func testKeysTypedDuringARewriteAreHeldAndComeBackInOrder() {
        var h = HeldKeys<String>()
        _ = h.beginRewrite()
        XCTAssertTrue(h.offer("shift-down", isOwn: false))
        XCTAssertTrue(h.offer("L", isOwn: false))
        XCTAssertTrue(h.offer("shift-up", isOwn: false))
        h.endRewrite()
        XCTAssertEqual(drain(&h), ["shift-down", "L", "shift-up"])
        XCTAssertFalse(h.isHolding)
        XCTAssertEqual(h.heldCount, 3)
    }

    func testTheAppsOwnEventsPassThrough() {
        var h = HeldKeys<String>()
        _ = h.beginRewrite()
        XCTAssertFalse(h.offer("backspace", isOwn: true), "the rewrite's own keys must reach the document")
        XCTAssertEqual(h.pending, 0)
    }

    func testNothingIsDeliveredWhileTheRewriteRuns() {
        var h = HeldKeys<String>()
        _ = h.beginRewrite()
        _ = h.offer("a", isOwn: false)
        guard case .paused = h.next() else { return XCTFail("delivered a key into a running rewrite") }
        XCTAssertTrue(h.isHolding)
        XCTAssertEqual(h.pending, 1)
    }

    func testAKeyTypedWhileTheQueueDrainsJoinsTheBack() {
        var h = HeldKeys<String>()
        _ = h.beginRewrite()
        _ = h.offer("a", isOwn: false)
        _ = h.offer("b", isOwn: false)
        h.endRewrite()
        guard case .deliver(let first) = h.next() else { return XCTFail() }
        XCTAssertTrue(h.offer("c", isOwn: false), "still holding until the queue is found empty")
        XCTAssertEqual([first] + drain(&h), ["a", "b", "c"])
    }

    func testTheHoldEndsOnlyWhenTheQueueIsFoundEmpty() {
        var h = HeldKeys<String>()
        _ = h.beginRewrite()
        h.endRewrite()
        XCTAssertTrue(h.isHolding, "ending the rewrite does not end the hold; an empty queue does")
        guard case .finished = h.next() else { return XCTFail() }
        XCTAssertFalse(h.isHolding)
        XCTAssertFalse(h.offer("a", isOwn: false))
    }

    /// A replayed space finishes the next word, and its rewrite starts while later keys are still
    /// queued. They must wait for that rewrite too, and stay ahead of anything typed after them.
    func testASecondRewriteDuringTheDrainPausesItAndKeepsTheOrder() {
        var h = HeldKeys<String>()
        _ = h.beginRewrite()
        _ = h.offer("space", isOwn: false)
        _ = h.offer("x", isOwn: false)
        h.endRewrite()
        guard case .deliver("space") = h.next() else { return XCTFail() }
        _ = h.beginRewrite()
        guard case .paused = h.next() else { return XCTFail("x would land inside the second rewrite") }
        _ = h.offer("y", isOwn: false)
        h.endRewrite()
        XCTAssertEqual(drain(&h), ["x", "y"])
        XCTAssertEqual(h.heldCount, 3, "one hold, counted across both rewrites")
    }

    func testAStuckRewriteExpiresAndReleasesTheKeys() {
        var h = HeldKeys<String>()
        let token = h.beginRewrite()
        _ = h.offer("a", isOwn: false)
        XCTAssertTrue(h.expire(token))
        XCTAssertEqual(drain(&h), ["a"])
        XCTAssertFalse(h.isHolding)
    }

    func testExpiryOfAFinishedRewriteDoesNothing() {
        var h = HeldKeys<String>()
        let token = h.beginRewrite()
        h.endRewrite()
        XCTAssertFalse(h.expire(token))
    }

    func testExpiryOfAnEarlierRewriteDoesNotEndALaterOne() {
        var h = HeldKeys<String>()
        let first = h.beginRewrite()
        h.endRewrite()
        _ = h.beginRewrite()
        XCTAssertFalse(h.expire(first), "the later rewrite has its own limit")
        XCTAssertTrue(h.isRewriting)
    }
}
