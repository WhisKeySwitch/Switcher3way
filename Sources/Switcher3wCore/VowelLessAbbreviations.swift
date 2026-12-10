import Foundation

/// Abbreviations with no vowel that people type as themselves: units, weekdays, chat shorthand.
/// The vowel-less held-word rule (`NWayResolver.heldWordSettlesAlone`) treats a short word with no
/// vowel of the typed language as keyboard noise and converts it on its own. These are the
/// exceptions: a listed word waits for the phrase like any other short word.
///
/// The list began as a test fixture, which is how `шт` was missed: the Windows rule read "0 of 76"
/// against a fixture that did not hold it, and a user's "3 кг 2 шт" became "3 кг 2 in" 22 times in
/// two days (`openspec/changes/windows-field-fixes-after-0-8-0`). `шт` is also kept out of the
/// short-word lists on purpose (`ShortWordReview.mirrors`), so that `in` typed on a Cyrillic layout
/// is not taken for a word; listing it here does not change that. It only stops the word
/// converting alone.
///
/// The rule is off on macOS, so this table changes nothing here today. It is the source of the
/// Windows table (`windows/src/Switcher3way.Core/VowelLessAbbreviations.cs`);
/// `scripts/vowel-less-tables.py --check` fails when they differ.
public enum VowelLessAbbreviations {

    /// Is this word a known vowel-less abbreviation of the language? Case is ignored.
    public static func contains(_ core: String, lang: String) -> Bool {
        words[String(lang.prefix(2))]?.contains(core.lowercased()) ?? false
    }

    public static let words: [String: Set<String>] = [
        "uk": [
            "хз", "пн", "вт", "ср", "чт", "пт", "сб", "нд", "тд", "тп", "др", "мб", "млн", "грн",
            "смс", "тчк", "тг", "тк", "кг", "км", "мм", "см", "мс", "тб", "гб",
            "шт", "гл", "фт",
        ],
        "ru": [
            "хз", "пн", "вт", "ср", "чт", "пт", "сб", "вс", "тд", "тп", "др", "мб", "млн", "грн",
            "смс", "тчк", "тг", "тк", "кг", "км", "мм", "см", "мс", "тб", "гб",
            "шт", "гл", "фт",
        ],
        "en": [
            "msg", "pwd", "cmd", "src", "dst", "tbd", "btw", "thx", "pls", "rn", "ty", "np",
            "gg", "brb", "gtg", "tl", "dr", "hr", "mr", "mrs", "st", "pm", "km", "kg", "mm", "px",
        ],
    ]
}
