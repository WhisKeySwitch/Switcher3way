namespace Switcher3way.Core;

/// <summary>
/// Corrects a word typed in the right layout that begins with two capitals by mistake: "ВІтаю" →
/// "Вітаю" (openspec/changes/correct-two-initial-capitals). An optional setting, off by default.
///
/// This is not a layout decision and is kept out of <c>NWayResolver.Evaluate</c>
/// on purpose: the resolver's measured numbers do not move, and the feature is one <c>if</c> in the
/// engine. The engine asks here when the resolver has just said "a real word of the language being
/// typed, leave it" (<see cref="Switcher3way.Core.KeepReason.ValidInCurrent"/>); that verdict is the dictionary
/// evidence this rule needs.
///
/// The dictionary is asked about the lowercase word, not about the word as typed, so that both
/// ports apply one rule: the macOS spelling service accepts "ВІтаю" exactly as written and cannot
/// say that the capitals are wrong.
/// </summary>
public static class CapitalCorrection
{
    /// <summary>
    /// Why a word of the two-capital shape was left alone. Logged, so that a rule which refused and
    /// a rule which never ran do not leave the same evidence.
    /// </summary>
    public enum KeepReason
    {
        /// <summary>"IDs", "PCs", "МВт": under <see cref="SoftGates.ShiftSlipFloor"/> the shape is an abbreviation.</summary>
        TooShort,
        /// <summary>Under Caps Lock a capital says nothing about what the user meant.</summary>
        CapsLock,
        /// <summary>Not a word of the language being typed: a name, jargon, or code.</summary>
        NotAWord,
        /// <summary>One of the few real words written this way ("ВКонтакте", "XEmacs").</summary>
        WrittenThisWay,
    }

    /// <summary>
    /// The answer. <see cref="Corrected"/> is the text to rewrite the word as (the layout does not
    /// move); otherwise <see cref="Kept"/> says why not. Both null: the word does not start with two
    /// capitals followed by lowercase, and there is nothing to say.
    /// </summary>
    public readonly record struct Verdict(string? Corrected, KeepReason? Kept)
    {
        public static readonly Verdict NotApplicable = new(null, null);
        public bool IsApplicable => Corrected is not null || Kept is not null;
    }

    /// <param name="typed">The whole token as it is on screen, punctuation included ("(ВІтаю!").</param>
    /// <param name="isWordOfCurrentLanguage">The resolver's ValidInCurrent verdict for this token.</param>
    /// <param name="capsLock">Caps Lock state when the word was typed.</param>
    public static Verdict Decide(string typed, bool isWordOfCurrentLanguage, bool capsLock)
    {
        var core = SoftGates.LetterCore(typed);
        if (!HasTwoCapitalShape(core)) return Verdict.NotApplicable;
        if (capsLock) return new Verdict(null, KeepReason.CapsLock);
        if (!SoftGates.IsShiftSlip(core)) return new Verdict(null, KeepReason.TooShort);
        if (!isWordOfCurrentLanguage) return new Verdict(null, KeepReason.NotAWord);
        if (TwoCapitalWords.Contains(core)) return new Verdict(null, KeepReason.WrittenThisWay);
        return new Verdict(SoftGates.LoweringSecondCapital(typed), null);
    }

    /// <summary>
    /// Two capitals, then at least one letter, and no capital after the second. Looser than
    /// <see cref="SoftGates.IsShiftSlip"/> only in length, so that a short word gets a logged reason.
    /// </summary>
    public static bool HasTwoCapitalShape(string core)
    {
        if (core.Length < 3 || !char.IsUpper(core[0]) || !char.IsUpper(core[1])) return false;
        for (var i = 2; i < core.Length; i++)
            if (char.IsUpper(core[i])) return false;
        return true;
    }
}

/// <summary>
/// The words correctly written with two initial capitals, five letters or longer. There are six in
/// the four bundled dictionaries (en, uk, ru, bg: about 625,000 entries); the other 21 entries of
/// this shape are units and short forms ("МВт", "GHz", "OSes"), which the length floor already
/// leaves alone. <c>scripts/two-capital-sweep.py</c> lists them and, with <c>--check</c>, fails when
/// a dictionary holds one that this table and the Swift one do not. Keep the two tables identical.
///
/// The lowercase form of these is not a Hunspell word, so the table is a second lock here. On
/// macOS, where the spelling service is not case-sensitive in Cyrillic, it is the only one.
/// </summary>
public static class TwoCapitalWords
{
    internal static readonly HashSet<string> Words = new()
    {
        "hbase", "xemacs",
        "вконтакте", "вконтакті", "єсівський", "зсушниця",
    };

    /// <summary>
    /// True for a listed word and for its inflected forms: a word of seven letters or more that
    /// shares all but the last two letters of a listed one ("ЄСівського", "ВКонтакту").
    /// </summary>
    public static bool Contains(string core)
    {
        var w = core.ToLowerInvariant();
        if (Words.Contains(w)) return true;
        if (w.Length < 7) return false;
        foreach (var listed in Words)
            if (listed.Length >= 7 && w.StartsWith(listed[..^2], StringComparison.Ordinal)) return true;
        return false;
    }
}
