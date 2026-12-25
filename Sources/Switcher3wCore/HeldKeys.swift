import Foundation

/// The keys a user types while a word is being rewritten, held back and handed on afterwards.
///
/// A rewrite erases the typed word and inserts the converted one. A key that arrives in between
/// lands in the gap, and aborting cannot fix that: the key is already in the document, and the
/// restored characters go in after it (field log, 2026-11-04: `cycle abort: user typed (erased
/// 1/11, restored)`). So for the length of a rewrite the app swallows the user's keys and queues
/// them here, and delivers them once the rewrite and its layout switch are done.
///
/// This type is the rules only: what is held, in what order it comes back, and when the hold ends.
/// The event tap that feeds it and the posting that drains it live in the app (`KeyHold`).
/// It is not thread-safe; the owner serialises access.
public struct HeldKeys<Event> {

    /// Keys are being swallowed. True from the start of a rewrite until the queue is found empty
    /// with no rewrite running.
    public private(set) var isHolding = false
    /// A rewrite is in flight. Nothing is delivered while this is true: a key replayed now would
    /// land inside the rewrite, which is the defect this exists to prevent.
    public private(set) var isRewriting = false
    /// How many events this hold has swallowed. Logged as a count; the keys themselves never are.
    public private(set) var heldCount = 0

    private var queue: [Event] = []
    private var generation = 0

    public init() {}

    public var pending: Int { queue.count }

    // MARK: - An Enter that ends a word (openspec/changes/archive/2026-12-25-convert-a-word-sent-with-enter)
    //
    // The Enter is swallowed before it reaches the application, so the word can still be rewritten
    // in place; it is delivered once, first, when the word has been decided. Until then nothing
    // behind it is delivered either. A rewrite started for the word joins the same hold, and the
    // Enter goes after that rewrite, as a held key always does.

    /// An Enter is held and the word before it has not been decided. Delivery waits for it.
    public private(set) var isEnterHeld = false
    /// The decision has claimed the held Enter for a rewrite: from here the rewrite's own limit
    /// applies, and the Enter's limit may not deliver it into the middle of that rewrite.
    public private(set) var isEnterClaimed = false
    private var enterGeneration = 0

    /// An Enter arrived after a word. Starts a hold with the Enter at its head and returns a token
    /// for `expireEnter`. nil when a hold is already running: an Enter typed during a rewrite is an
    /// ordinary held key, queued with the others.
    public mutating func holdEnter(_ event: Event) -> Int? {
        guard !isHolding else { return nil }
        isHolding = true
        heldCount = 1
        queue = [event]
        isEnterHeld = true
        isEnterClaimed = false
        enterGeneration += 1
        return enterGeneration
    }

    /// The decision wants to rewrite the word. True if the Enter is still held, and from now on its
    /// limit cannot deliver it; false if it has already gone, and then the word must not be touched:
    /// the line break is in the document after it.
    public mutating func claimEnter() -> Bool {
        guard isEnterHeld else { return false }
        isEnterClaimed = true
        return true
    }

    /// The word has been decided (or abandoned). The Enter may go, after a rewrite if one is running.
    /// False if no Enter was held.
    @discardableResult
    public mutating func releaseEnter() -> Bool {
        guard isEnterHeld else { return false }
        isEnterHeld = false
        isEnterClaimed = false
        return true
    }

    /// The held Enter returned `token` has waited past its limit with no decision. Releases it,
    /// unless the decision has claimed it for a rewrite or a later Enter is held.
    public mutating func expireEnter(_ token: Int) -> Bool {
        guard isEnterHeld, !isEnterClaimed, token == enterGeneration else { return false }
        isEnterHeld = false
        return true
    }

    /// A rewrite is starting. Returns a token for `expire`. A rewrite that starts while an earlier
    /// hold is still draining joins it: the keys already queued stay in order ahead of new ones.
    public mutating func beginRewrite() -> Int {
        generation += 1
        isRewriting = true
        if !isHolding {
            isHolding = true
            heldCount = 0
        }
        return generation
    }

    /// The rewrite finished, or was abandoned. Delivery may resume.
    public mutating func endRewrite() {
        isRewriting = false
    }

    /// The rewrite that returned `token` has run past its time limit. Ends it so the keyboard is
    /// not kept by a rewrite that is stuck. False if that rewrite already ended, or a later one
    /// has started (whose own limit applies).
    public mutating func expire(_ token: Int) -> Bool {
        guard isRewriting, token == generation else { return false }
        isRewriting = false
        return true
    }

    /// An event arrived at the tap. True means it was queued and must be swallowed. The app's own
    /// events (the rewrite's backspaces and insert, and replays of held keys) are never held.
    public mutating func offer(_ event: Event, isOwn: Bool) -> Bool {
        guard isHolding, !isOwn else { return false }
        queue.append(event)
        heldCount += 1
        return true
    }

    public enum Next {
        /// Deliver this event, then ask again.
        case deliver(Event)
        /// A rewrite is running, or a held Enter awaits its word's decision. Stop delivering; the
        /// hold continues and `next` is asked again when the rewrite ends or the Enter is released.
        case paused
        /// Nothing left. The hold has ended, in the same step that found the queue empty, so no
        /// key can arrive between "empty" and "no longer holding" and be delivered out of order.
        case finished
    }

    public mutating func next() -> Next {
        if isRewriting || isEnterHeld { return .paused }
        if queue.isEmpty {
            isHolding = false
            return .finished
        }
        return .deliver(queue.removeFirst())
    }
}
