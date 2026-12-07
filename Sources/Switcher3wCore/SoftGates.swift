import Foundation

/// The cheap vetoes applied before any dictionary lookup: we let a word into the detector only if
/// it is a "real" word, and not a single letter, an acronym, or code. Precision-first — on doubt,
/// false. Shared by the 2-way path (`LayoutDetector.decide`) and the N-way resolver.
public enum SoftGates {

    public static func passes(_ typed: String, capsLock: Bool) -> Bool {
        guard typed.count >= 2 else { return false }                  // 1 letter (я/a/i/і): hopelessly ambiguous between layouts
        // digits/punctuation/URL/code/email — with one exception: an apostrophe or hyphen INSIDE the
        // word. `you're`, `it's`, `кто-то`, `будь-ласка` are ordinary words of these languages, they
        // already pass when typed in their own layout, and vetoing them as code cost `You're`,
        // `That's` and `Кто-то` their conversion in a field log. Edges are trimmed by `letterCore`
        // before this runs, so an apostrophe can only be internal here — but check anyway.
        let chars = Array(typed)
        for (i, c) in chars.enumerated() where !c.isLetter {
            guard Self.isWordJoiner(c), i > 0, i < chars.count - 1 else { return false }
        }
        // Applied whatever the shift state: a token drawn from two alphabets is a code identifier,
        // and Caps Lock has nothing to do with alphabets. This veto used to share a function with
        // the camelCase one below and was skipped along with it — so `приvit` passed the gates
        // under Caps Lock, which nobody chose.
        if isMixedScript(typed) { return false }
        // Under Caps Lock all text is UPPERCASE, so neither "is it an acronym" nor "does it carry
        // an internal capital" can tell us anything — that is the whole reason for this exemption.
        if !capsLock {
            if isAllCaps(typed) { return false }                      // acronyms
            // camelCase / PascalCase, except a Shift held one letter too long (`ВІтаю`)
            if hasInternalCapital(typed) && !isShiftSlip(typed) { return false }
        }
        return true
    }

    /// The non-letters a word may carry inside it and still be a word: the apostrophe (straight or
    /// typographic) and the hyphen. Nothing else — a digit, a slash, an underscore is code.
    static func isWordJoiner(_ c: Character) -> Bool {
        c == "'" || c == "\u{2019}" || c == "-"
    }

    static func isAllCaps(_ s: String) -> Bool {
        s == s.uppercased() && s != s.lowercased()
    }

    /// An internal capital — camelCase/PascalCase, almost always code rather than a word.
    /// Meaningless while Caps Lock is down, which is why `passes` gates it on that.
    static func hasInternalCapital(_ s: String) -> Bool {
        for (i, c) in s.enumerated() where i > 0 && c.isUppercase { return true }
        return false
    }

    /// Shortest word whose two leading capitals are read as a slip. Below it the shape belongs to
    /// plurals of abbreviations and to units: `IDs`, `PCs`, `URLs`, `МВт`. `IDs` on a Russian
    /// layout is `ШВы`, a real word.
    public static let shiftSlipFloor = 5

    /// A word begun with Shift held one letter too long: two capitals, then lowercase only.
    /// `ВІтаю`, `THanks`. This is a typing slip, not camelCase. A field log had one user write
    /// every greeting this way, 16 of 16, and the five typed in the wrong layout were all refused
    /// as code identifiers (December 2026).
    public static func isShiftSlip(_ core: String) -> Bool {
        let c = Array(core)
        guard c.count >= shiftSlipFloor, c[0].isUppercase, c[1].isUppercase else { return false }
        return !c[2...].contains { $0.isUppercase }
    }

    /// `converted` with the slip's second capital lowered: `ВІтаю!` becomes `Вітаю!`. Only for
    /// text that is being rewritten anyway. When the conversion changes no letter (`ЗНову`, a
    /// Ukrainian word typed on the Russian layout: every one of its keys gives the same letter on
    /// both) the text comes back untouched, so that a change of layout alone does not turn into a
    /// rewrite, unless `evenIfLayoutOnly`: that is the capital-correction setting, under which the
    /// user has asked for exactly that rewrite. Nothing is repaired under Caps Lock, where capitals
    /// mean nothing.
    public static func repairingShiftSlip(_ converted: String, typed: String, capsLock: Bool,
                                          evenIfLayoutOnly: Bool = false) -> String {
        guard !capsLock else { return converted }
        guard evenIfLayoutOnly || converted.lowercased() != typed.lowercased() else { return converted }
        guard isShiftSlip(letterCore(converted)) else { return converted }
        return loweringSecondCapital(converted)
    }

    /// `token` with the second letter of its letter core in lowercase. No questions asked: the
    /// caller has decided that the capital is a slip.
    public static func loweringSecondCapital(_ token: String) -> String {
        var chars = Array(token)
        let range = coreRange(count: chars.count) { !chars[$0].isLetter }
        guard range.count >= 2 else { return token }
        let lowered = Array(chars[range.lowerBound + 1].lowercased())
        guard lowered.count == 1 else { return token }
        chars[range.lowerBound + 1] = lowered[0]
        return String(chars)
    }

    /// A word that was repaired when it was first shown stays repaired when a phrase correction
    /// renders it again from its keys, which still carry the Shift: `ВІтаю` must not come back.
    /// `shown` is what is on screen now.
    public static func keepingRepair(_ rerendered: String, shown: String) -> String {
        let old = Array(letterCore(shown))
        guard old.count >= 2, old[0].isUppercase, !old[1].isUppercase,
              isShiftSlip(letterCore(rerendered)) else { return rerendered }
        return loweringSecondCapital(rerendered)
    }

    /// Latin and Cyrillic letters in the same token → code, not a word. Independent of letter case,
    /// so unlike the two vetoes above this one is applied in every shift state.
    static func isMixedScript(_ s: String) -> Bool {
        var hasLatin = false, hasCyrillic = false
        for u in s.unicodeScalars {
            switch u.value {
            case 0x41...0x5A, 0x61...0x7A: hasLatin = true
            case 0x0400...0x04FF: hasCyrillic = true
            default: break
            }
        }
        return hasLatin && hasCyrillic
    }

    /// The contiguous range of `chars` with leading/trailing characters that satisfy `drop` removed.
    static func coreRange(count: Int, drop: (Int) -> Bool) -> Range<Int> {
        var lo = 0, hi = count
        while lo < hi && drop(lo) { lo += 1 }
        while hi > lo && drop(hi - 1) { hi -= 1 }
        return lo..<hi
    }

    /// The word's letter core: the text with leading/trailing non-letters trimmed. Validation runs
    /// on the core so a trailing "!" or a leading "(" doesn't hide an otherwise-valid word, while
    /// the whole token is still re-rendered on output.
    public static func letterCore(_ chars: [Character]) -> String {
        String(chars[coreRange(count: chars.count) { !chars[$0].isLetter }])
    }

    public static func letterCore(_ s: String) -> String {
        letterCore(Array(s))
    }
}
