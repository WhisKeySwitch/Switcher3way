import Foundation

/// Words spelled only with the letters of Roman numerals.
///
/// Every Latin-script `NSSpellChecker` dictionary — English, German, French, Spanish, Italian —
/// accepts any string made of `i v x l c d m`, numeral or not: `mdxd`, `iicm`, `dmxl` are all
/// "valid" (macOS 27). Those letters sit on the ЙЦУКЕН keys `ш м ч д с в ь` and on BDS keys of
/// common Bulgarian letters, so a Cyrillic word or typo built from them read as a word of every
/// Latin language: in the combination measurement, `майа`→`mdxd` and `ссъм`→`iicm` were a third of
/// the Bulgarian typos converting into French.
///
/// So for such a string the dictionary is not believed unless the word is a real one. Under four
/// letters `ShortWords` already decides; from four up, the real words are few enough to list.
public enum RomanLetters {

    static let letters: Set<Character> = ["i", "v", "x", "l", "c", "d", "m"]

    /// Real words of four or more letters made only of `ivxlcdm`, per Latin language.
    static let words: [String: Set<String>] = [
        "en": ["civil", "vivid", "livid", "mimic", "mild", "mill", "dill"],
        "fr": ["civil", "mille"],
        "it": ["civili", "mille", "vivi", "dici"],
    ]

    /// Is the dictionary's verdict on this (lower-cased letter core) believable? True unless the
    /// word is Latin-script, four letters or more, built only from Roman-numeral letters, and not
    /// a known word.
    public static func admits(_ core: String, lang: String) -> Bool {
        guard LanguageProfile.of(lang)?.script == .latin, core.count >= ShortWords.appliesBelow else { return true }
        let lower = core.lowercased()
        guard lower.allSatisfy(letters.contains) else { return true }
        return words[String(lang.prefix(2))]?.contains(lower) ?? false
    }
}
