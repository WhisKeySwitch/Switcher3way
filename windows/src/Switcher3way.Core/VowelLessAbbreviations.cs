namespace Switcher3way.Core;

/// <summary>
/// Abbreviations with no vowel that people type as themselves: units, weekdays, chat shorthand.
/// The vowel-less held-word rule (<see cref="NWayResolver.HeldWordSettlesAlone"/>) treats a short
/// word with no vowel of the typed language as keyboard noise and converts it on its own. These
/// are the exceptions: a listed word waits for the phrase like any other short word.
///
/// The list began as a test fixture, which is how <c>шт</c> was missed: the rule read "0 of 76"
/// against a fixture that did not hold it, and a user's "3 кг 2 шт" became "3 кг 2 in" 22 times in
/// two days (<c>openspec/changes/windows-field-fixes-after-0-8-0</c>). <c>шт</c> is also kept out of
/// the short-word lists on purpose, so that <c>in</c> typed on a Cyrillic layout is not taken for a
/// word; listing it here does not change that. It only stops the word converting alone.
///
/// <c>VowelLessEnumerationTests</c> lists every string the rule can convert and fails on one that
/// is neither here nor in its reviewed noise list.
///
/// <para>The same table as <c>Sources/Switcher3wCore/VowelLessAbbreviations.swift</c>;
/// <c>scripts/vowel-less-tables.py --check</c> fails when they differ.</para>
/// </summary>
public static class VowelLessAbbreviations
{
    /// <summary>Is this word a known vowel-less abbreviation of the language? Case is ignored.</summary>
    public static bool Contains(string core, string lang)
    {
        var two = lang.Length <= 2 ? lang : lang.Substring(0, 2);
        return Words.TryGetValue(two, out var list) && list.Contains(core.ToLowerInvariant());
    }

    public static readonly IReadOnlyDictionary<string, HashSet<string>> Words = new Dictionary<string, HashSet<string>>
    {
        ["uk"] = new()
        {
            "хз", "пн", "вт", "ср", "чт", "пт", "сб", "нд", "тд", "тп", "др", "мб", "млн", "грн",
            "смс", "тчк", "тг", "тк", "кг", "км", "мм", "см", "мс", "тб", "гб",
            "шт", "гл", "фт",
        },
        ["ru"] = new()
        {
            "хз", "пн", "вт", "ср", "чт", "пт", "сб", "вс", "тд", "тп", "др", "мб", "млн", "грн",
            "смс", "тчк", "тг", "тк", "кг", "км", "мм", "см", "мс", "тб", "гб",
            "шт", "гл", "фт",
        },
        ["en"] = new()
        {
            "msg", "pwd", "cmd", "src", "dst", "tbd", "btw", "thx", "pls", "rn", "ty", "np",
            "gg", "brb", "gtg", "tl", "dr", "hr", "mr", "mrs", "st", "pm", "km", "kg", "mm", "px",
        },
    };
}
