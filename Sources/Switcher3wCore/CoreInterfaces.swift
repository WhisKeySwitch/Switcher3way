import Foundation

/// One keystroke in the conversion buffer. For normal local input the keyCode is known
/// (char == nil). For input forwarded via remote desktop, Apple Screen Sharing
/// sends keyCode 0 + the character itself — then char != nil, and conversion goes by the
/// character, not by the useless keyCode 0 (keyCode 0 is what produced the runaway repeat).
public struct TypedKey: Sendable, Equatable {
    public let keyCode: UInt16
    public let shift: Bool
    public let caps: Bool
    public var char: Character?

    public init(keyCode: UInt16, shift: Bool, caps: Bool, char: Character? = nil) {
        self.keyCode = keyCode
        self.shift = shift
        self.caps = caps
        self.char = char
    }
}

/// An installed keyboard layout, reduced to what the detection logic needs. The platform type
/// (`TISInputSource` on macOS) stays behind `LayoutCatalog` so the core has no Carbon dependency.
public struct Layout: Sendable, Equatable {
    public let id: String
    /// 2-letter language code (ru/uk/en…).
    public let lang: String
    /// The layout transliterates Latin rather than scrambling it: its `a e i o u` keys type that
    /// language's vowels (Bulgarian Phonetic types `reda` as `реда`). English typos then render as
    /// real words of the other language, so such a layout is not an automatic-fix target — see
    /// `NWayResolver.evaluate`.
    public let transliterates: Bool

    public init(id: String, lang: String, transliterates: Bool = false) {
        self.id = id
        self.lang = lang
        self.transliterates = transliterates
    }
}

/// Word validation in a language. Production is `NSSpellChecker`; tests supply a fixed word set,
/// so results never depend on which dictionaries the developer's machine happens to have.
/// (Mirrors `IDictionaryValidator` in the Windows port.)
@MainActor
public protocol DictionaryValidating {
    func isAvailable(_ lang: String) -> Bool
    func isValidWord(_ word: String, lang: String) -> Bool

    /// The language's letters, for generating the neighbours of a word in `TypoGuard.nearMiss`.
    /// Empty means "unknown", and the near-miss check simply does not run — which is why there is a
    /// default: a validator that cannot answer should not have to, and degrading to the previous
    /// behaviour is safer than vetoing everything.
    ///
    /// The Windows port takes this from the Hunspell dictionary's own `TRY` line. `NSSpellChecker`
    /// exposes nothing equivalent, so the macOS adapter derives it from the keyboard layout of that
    /// language — which is arguably the more honest source anyway: a language's letters are the
    /// letters its layout types.
    func alphabet(_ lang: String) -> String

    /// The language's vowels, for `WordShape.isPlausible` (the gibberish-rescue path). Same
    /// fail-open convention as `alphabet(_:)`: empty means "unknown", and the rescue simply does
    /// not run — a validator that cannot answer must not cause conversions.
    func vowels(_ lang: String) -> String

    /// Asked immediately before acting on this language's dictionary evidence: is the dictionary
    /// answering correctly *right now*?
    ///
    /// Periodic health checks are not enough for the direction that does damage. A dictionary that
    /// starts accepting keyboard mash mid-episode would convert a name into noise (`Natalie` →
    /// `Тфефдшу`, seen in the field) and take the layout with it, and any interval between checks
    /// is a window for exactly that. Conversions are rare compared to keystrokes, so the check is
    /// affordable here and nowhere else.
    ///
    /// Defaults to true: an adapter that cannot verify itself is trusted exactly as before.
    func verifyTrust(_ lang: String) -> Bool

    /// Whether `isAvailable` answered false because the dictionary is installed but currently
    /// distrusted (it failed its canaries), as opposed to not being installed at all.
    ///
    /// The distinction matters to the resolver. A language with no dictionary is not a
    /// candidate; a language whose dictionary is lying still IS one — its rendering exists and
    /// the user may well have meant it — only its verdict is unusable. Dropping it from the
    /// candidate set made the machine look two-language for a minute, and every Ukrainian word
    /// typed on the English layout in that minute converted into Russian unopposed (`Вітаю` →
    /// `Вытаю`, field log 2026-09-16..24, six times). Defaults to false.
    func isQuarantined(_ lang: String) -> Bool
}

public extension DictionaryValidating {
    func alphabet(_ lang: String) -> String { "" }
    func vowels(_ lang: String) -> String { "" }
    func verifyTrust(_ lang: String) -> Bool { true }
    func isQuarantined(_ lang: String) -> Bool { false }
}

/// Installed layouts and how keystrokes render in them. Production wraps the TIS input-source
/// APIs; tests supply a fixed catalog. (Mirrors `ILayoutCatalog` in the Windows port.)
@MainActor
public protocol LayoutCatalog {
    func installedLayouts() -> [Layout]
    func currentLayoutID() -> String
    /// How the typed keycodes look in a specific layout, or nil when they cannot be rendered
    /// (no layout data, or characters forwarded through a remote desktop).
    func render(_ keys: [TypedKey], layoutID: String) -> String?
    /// Each key on its own in the layout — nil for a key that types nothing alone (a dead key).
    /// For checks that need to know what one key typed, which a composed rendering cannot say.
    func renderEachKey(_ keys: [TypedKey], layoutID: String) -> [Character?]
}

public extension LayoutCatalog {
    func renderEachKey(_ keys: [TypedKey], layoutID: String) -> [Character?] {
        keys.map { key in render([key], layoutID: layoutID).flatMap { $0.count == 1 ? $0.first : nil } }
    }
}

/// The user's word exception lists. (Mirrors `IAlwaysConvertList` and the never-convert check.)
@MainActor
public protocol WordExceptionList {
    /// An EXPLICIT override matched against the CONVERTED (target) form — the intended result, not
    /// the mistyped form, so a correctly typed word doesn't cause ping-pong.
    func isAlwaysConvert(_ converted: String) -> Bool
    /// Never convert — matched on either side of the pair.
    func isNeverConvert(_ typed: String, _ converted: String) -> Bool
}

/// Log sink for the core. The executable wires this to `rslog` at startup; in tests it stays a
/// no-op, so the core carries no file-I/O or UserDefaults dependency.
public enum CoreLog {
    nonisolated(unsafe) private static var sink: (@Sendable (String) -> Void)?
    nonisolated(unsafe) private static var alertSink: (@Sendable (String) -> Void)?

    public static func install(_ sink: @escaping @Sendable (String) -> Void,
                               alert: (@Sendable (String) -> Void)? = nil) {
        Self.sink = sink
        Self.alertSink = alert
    }

    public static func write(_ message: String) {
        sink?(message)
    }

    /// For failures the user could never report otherwise (a quarantined dictionary is the app
    /// silently "not working"). The executable wires this to `logAlways`, so it lands in the log
    /// file even with debug logging off; falls back to the ordinary sink when not wired.
    public static func alert(_ message: String) {
        (alertSink ?? sink)?(message)
    }
}
