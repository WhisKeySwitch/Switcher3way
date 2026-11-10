import Foundation

/// Which apostrophe words are words, in the languages that have them.
///
/// `NSSpellChecker` judges an apostrophe word piece by piece, so it accepts `fr'd`, `w'go`, `l'ed`,
/// `em'e` and `me''e`. Nobody types those — but the Bulgarian layout puts `ч` on the US apostrophe
/// key, so Bulgarian typed with the English layout active, and Bulgarian typos, render as exactly
/// such strings. Measured on en+bg: 8 of the 13 Bulgarian typos that converted into English were
/// these. Once contractions were let through the soft gates (1.6.0), the dictionary's verdict on
/// them was believed as it stood.
///
/// Apostrophe words are a small closed grammar in each of these languages, so the rule is stated
/// rather than learnt:
/// - English: `'s` after anything (possessive, `it's`), `n't` after its verb, and `'d 'll 're 've 'm`
///   after the pronouns that take them — plus the few fixed words that fit none of those.
/// - French and Italian: an elided article, pronoun or conjunction before a word (`l'eau`, `qu'il`,
///   `jusqu'à`; `dell'anno`, `un'altra`, `c'è`).
/// Other languages are not judged; Ukrainian `п'ять` is untouched.
public enum Contractions {

    static let pronouns: Set<String> = [
        "i", "you", "he", "she", "it", "we", "they", "who", "that", "there", "what", "where",
        "how", "here", "why", "when", "this",
    ]

    static let fixed: Set<String> = [
        "o'clock", "y'all", "ma'am", "ne'er", "e'er", "rock'n'roll", "'cause",   // en
        "aujourd'hui", "prud'homme", "presqu'île", "quelqu'un", "quelqu'une",     // fr
    ]

    /// The elided forms of French that stand before an apostrophe.
    static let frenchElisions: Set<String> = [
        "c", "d", "j", "l", "m", "n", "s", "t", "qu", "jusqu", "lorsqu", "puisqu", "quoiqu", "presqu",
    ]

    /// The elided forms of Italian: articles and articulated prepositions, pronouns, and the
    /// adjectives and adverbs that elide before a vowel (`bell'idea`, `com'è`, `anch'io`).
    static let italianElisions: Set<String> = [
        "l", "dell", "all", "dall", "nell", "sull", "coll", "un", "c", "d", "m", "t", "s", "v", "n",
        "quest", "quell", "bell", "sant", "com", "dov", "cos", "quand", "anch", "tutt", "buon", "nessun",
    ]

    /// Is the dictionary's verdict on this (lower-cased letter core) believable? True for anything
    /// without an apostrophe, and for languages whose apostrophes are not judged here.
    public static func admits(_ core: String, lang: String) -> Bool {
        let word = core.lowercased().replacingOccurrences(of: "\u{2019}", with: "'")
        guard word.contains("'") else { return true }
        if fixed.contains(word) { return true }
        let parts = word.split(separator: "'", omittingEmptySubsequences: false).map(String.init)
        let code = String(lang.prefix(2))
        switch code {
        case "en", "fr", "it": break
        default: return true
        }
        guard parts.count == 2, let stem = parts.first, let rest = parts.last,
              !stem.isEmpty, !rest.isEmpty else { return false }
        switch code {
        case "en":
            switch rest {
            case "s":                    return true
            case "t":                    return stem.count >= 2 && stem.hasSuffix("n")
            case "m":                    return stem == "i"
            case "d", "ll", "re", "ve":  return pronouns.contains(stem)
            default:                     return false
            }
        case "fr": return frenchElisions.contains(stem)
        default:   return italianElisions.contains(stem)   // it
        }
    }
}
