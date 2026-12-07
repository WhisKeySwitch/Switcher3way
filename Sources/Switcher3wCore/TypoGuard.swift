import Foundation

/// Tells a fumbled key apart from the wrong keyboard.
///
/// The resolver's original reasoning was: this is not a word here, but it is a word over there, so
/// the layout must be wrong. That reasoning has no way to express the far more common explanation —
/// you are typing your own language and you mistyped — and so it converts typos. A Ukrainian user
/// abandoned the Windows build over it: every fumble threw a word into English and dragged the
/// layout with it, leaving a long document with English debris scattered through it. The same
/// reasoning, and so the same defect, is here.
///
/// The missing evidence is cheap to get. If the language you are already typing in holds a word one
/// keystroke away from what you typed, the simple explanation is that you missed the key — not that
/// you silently changed keyboards for one word and changed back. That is what this measures.
///
/// Edits considered are the ones fingers actually make: a dropped letter, a doubled or inserted
/// letter, a wrong letter, and two letters swapped (Damerau–Levenshtein distance one).
///
/// A port of `TypoGuard` in the Windows core, deliberately line-for-line comparable with it.
@MainActor
public enum TypoGuard {

    /// Does `lang` hold a real word exactly one edit away from `typed`?
    ///
    /// Returns false when the validator cannot name the language's letters, so a dictionary that
    /// does not expose an alphabet degrades to the old behaviour rather than vetoing everything.
    public static func nearMiss(_ typed: String, lang: String, dict: DictionaryValidating) -> Bool {
        nearMiss(typed, lang: lang, dict: dict, skipSubstitutionAt: nil).found
    }

    /// The same test with some substitutions left out, and a note of whether that mattered.
    ///
    /// `skipSubstitutionAt` names positions where a substituted letter is not counted. The resolver
    /// names the positions typed on a key where the current layout and a same-script winner
    /// disagree (і/ы, є/э, ї/ъ): the letter there is explained by the wrong layout, so reading it as
    /// a slipped finger is the weaker story. Without this the guard kept a third of the words that
    /// prove a uk/ru writer is on the wrong layout, because the sibling language holds a cognate
    /// one substitution away at that very letter (`версыя` beside `версия`). Dropped, doubled,
    /// swapped and inserted letters are never skipped
    /// (openspec/changes/guard-sibling-layout-typos).
    ///
    /// `onlyAtSkipped` is true when no near miss counted but one was found at a skipped position:
    /// the rule, and nothing else, let the word through. It costs no extra lookups, and it is what
    /// lets a log show how often the rule fires.
    public static func nearMiss(_ typed: String, lang: String, dict: DictionaryValidating,
                                skipSubstitutionAt: ((Int) -> Bool)?) -> (found: Bool, onlyAtSkipped: Bool) {
        let chars = Array(typed)
        guard chars.count >= 2 else { return (false, false) }

        // A dropped letter — and, by the same test, a doubled one: "програмаа" minus a character is
        // "програма", so both fumbles are caught here.
        for i in chars.indices {
            var v = chars
            v.remove(at: i)
            if dict.isValidWord(String(v), lang: lang) { return (true, false) }
        }

        // Two adjacent letters swapped.
        for i in 0..<(chars.count - 1) {
            var v = chars
            v.swapAt(i, i + 1)
            if dict.isValidWord(String(v), lang: lang) { return (true, false) }
        }

        // A wrong or extra letter. This is the part that needs the alphabet, and it is why the
        // check is only consulted for words long enough for the answer to mean something: the
        // number of neighbours tried here grows with both the word and the alphabet.
        let alphabet = Array(dict.alphabet(lang))
        guard !alphabet.isEmpty else { return (false, false) }
        var atSkipped = false
        for c in alphabet {
            for i in 0...chars.count {
                var v = chars
                v.insert(c, at: i)
                if dict.isValidWord(String(v), lang: lang) { return (true, false) }
            }
            for i in chars.indices where chars[i] != c {
                let skipped = skipSubstitutionAt?(i) == true
                if skipped && atSkipped { continue }      // already known; no need to ask again
                var v = chars
                v[i] = c
                guard dict.isValidWord(String(v), lang: lang) else { continue }
                if skipped { atSkipped = true } else { return (true, false) }
            }
        }
        return (false, atSkipped)
    }
}
