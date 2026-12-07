import Foundation

/// Corrects a word typed in the right layout that begins with two capitals by mistake: `ВІтаю` →
/// `Вітаю` (openspec/changes/correct-two-initial-capitals). An optional setting, off by default.
///
/// This is not a layout decision and is kept out of `NWayResolver.evaluate` on purpose: the
/// resolver's measured numbers do not move, and the feature is one `if` in each app. The apps ask
/// here when `evaluate` has just said "a real word of the language being typed, leave it"
/// (`KeepReason.validInCurrent`); that verdict is the dictionary evidence this rule needs.
///
/// Why the dictionary is asked about the lowercase word, not about the word as typed: the macOS
/// spelling service accepts `ВІтаю` and `ПРивет` exactly as written (it rejects `THanks`), so it
/// cannot say that the capitals are wrong. Measured December 2026.
public enum CapitalCorrection {

    /// Why a word of the two-capital shape was left alone. Logged, so that a rule which refused
    /// and a rule which never ran do not leave the same evidence.
    public enum KeepReason: String {
        /// `IDs`, `PCs`, `МВт`: under `SoftGates.shiftSlipFloor` the shape is an abbreviation.
        case tooShort
        /// Under Caps Lock a capital says nothing about what the user meant.
        case capsLock
        /// Not a word of the language being typed: a name, jargon, or code. No evidence it is prose.
        case notAWord
        /// One of the few real words written this way (`ВКонтакте`, `XEmacs`).
        case writtenThisWay
    }

    public enum Verdict: Equatable {
        /// The word does not start with two capitals followed by lowercase. Nothing to say.
        case notApplicable
        /// Rewrite the word as this text. The layout does not move.
        case correct(String)
        case keep(KeepReason)
    }

    /// - Parameters:
    ///   - typed: the whole token as it is on screen, punctuation included (`(ВІтаю!`).
    ///   - isWordOfCurrentLanguage: the resolver's `validInCurrent` verdict for this token.
    public static func decide(typed: String, isWordOfCurrentLanguage: Bool, capsLock: Bool) -> Verdict {
        let core = SoftGates.letterCore(typed)
        guard hasTwoCapitalShape(core) else { return .notApplicable }
        if capsLock { return .keep(.capsLock) }
        guard SoftGates.isShiftSlip(core) else { return .keep(.tooShort) }
        guard isWordOfCurrentLanguage else { return .keep(.notAWord) }
        if TwoCapitalWords.contains(core) { return .keep(.writtenThisWay) }
        return .correct(SoftGates.loweringSecondCapital(typed))
    }

    /// Two capitals, then at least one letter, and no capital after the second. Looser than
    /// `SoftGates.isShiftSlip` only in length, so that a short word gets a logged reason.
    static func hasTwoCapitalShape(_ core: String) -> Bool {
        let c = Array(core)
        guard c.count >= 3, c[0].isUppercase, c[1].isUppercase else { return false }
        return !c[2...].contains { $0.isUppercase }
    }
}

/// The words correctly written with two initial capitals, five letters or longer. There are six in
/// the four dictionaries bundled with the Windows build (en, uk, ru, bg: about 625,000 entries);
/// the other 21 entries of this shape are units and short forms (`МВт`, `GHz`, `OSes`), which the
/// length floor already leaves alone. `scripts/two-capital-sweep.py` lists them and, with
/// `--check`, fails when a dictionary holds one that this table and the C# one do not.
///
/// On Windows the lowercase form of these is not a Hunspell word, so the table is a second lock
/// there. On macOS, where the spelling service is not case-sensitive in Cyrillic, it is the only one.
public enum TwoCapitalWords {

    static let words: Set<String> = [
        "hbase", "xemacs",
        "вконтакте", "вконтакті", "єсівський", "зсушниця",
    ]

    /// True for a listed word and for its inflected forms: a word of seven letters or more that
    /// shares all but the last two letters of a listed one (`ЄСівського`, `ВКонтакту`).
    public static func contains(_ core: String) -> Bool {
        let w = core.lowercased()
        if words.contains(w) { return true }
        guard w.count >= 7 else { return false }
        return words.contains { $0.count >= 7 && w.hasPrefix($0.dropLast(2)) }
    }
}
