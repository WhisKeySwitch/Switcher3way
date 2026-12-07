namespace Switcher3way.Core;

/// <summary>
/// Precision-first soft vetoes and letter-core trimming, shared by the auto and manual paths.
/// A faithful port of the macOS <c>LayoutDetector.passesSoftGates</c> + <c>NWayResolver.letterCore</c>.
/// A word enters detection only if it is a "real" word — not a single letter, an acronym, or code.
/// </summary>
public static class SoftGates
{
    /// <summary>
    /// True if <paramref name="typed"/> may be considered for conversion. Precision-first: on doubt,
    /// false. Callers pass the letter core (edge punctuation already trimmed).
    /// </summary>
    public static bool PassesSoftGates(string typed, bool capsLock)
    {
        if (typed.Length < 2) return false;                     // 1 letter (я/a/i/і): hopelessly ambiguous
        // digits/punctuation/URL/code/email — with one exception: an apostrophe or hyphen INSIDE the
        // word. "you're", "it's", "кто-то", "будь-ласка" are ordinary words of these languages and
        // already pass when typed in their own layout; vetoing them as code cost "You're", "That's"
        // and "Кто-то" their conversion in a field log. Edges are trimmed by LetterCore before this
        // runs, so a joiner can only be internal here — but check anyway.
        for (int i = 0; i < typed.Length; i++)
        {
            if (char.IsLetter(typed[i])) continue;
            if (!IsWordJoiner(typed[i]) || i == 0 || i == typed.Length - 1) return false;
        }
        // Under Caps Lock everything is UPPERCASE — not an acronym, not camelCase — so skip these two.
        if (!capsLock)
        {
            if (IsAllCaps(typed)) return false;                 // acronyms
            if (LooksLikeCodeIdentifier(typed)) return false;   // camelCase / mixed alphabets
        }
        return true;
    }

    /// <summary>
    /// The non-letters a word may carry inside it and still be a word: the apostrophe (straight or
    /// typographic) and the hyphen. Nothing else — a digit, a slash, an underscore is code.
    /// </summary>
    private static bool IsWordJoiner(char c) => c == '\'' || c == '\u2019' || c == '-';

    private static bool IsAllCaps(string s) =>
        s == s.ToUpperInvariant() && s != s.ToLowerInvariant();

    /// <summary>
    /// Looks like a code identifier: an internal capital (camelCase/PascalCase) or a mix of Latin
    /// and Cyrillic in one token → almost always code, not a word.
    /// </summary>
    private static bool LooksLikeCodeIdentifier(string s)
    {
        // An internal capital, except a Shift held one letter too long ("ВІтаю").
        if (!IsShiftSlip(s))
            for (int i = 1; i < s.Length; i++)
                if (char.IsUpper(s[i])) return true;

        bool hasLatin = false, hasCyrillic = false;
        foreach (var ch in s)
        {
            int u = ch;
            if ((u >= 0x41 && u <= 0x5A) || (u >= 0x61 && u <= 0x7A)) hasLatin = true;
            else if (u >= 0x0400 && u <= 0x04FF) hasCyrillic = true;
        }
        return hasLatin && hasCyrillic;
    }

    /// <summary>
    /// Shortest word whose two leading capitals are read as a slip. Below it the shape belongs to
    /// plurals of abbreviations and to units: "IDs", "PCs", "URLs", "МВт". "IDs" on a Russian layout
    /// is "ШВы", a real word.
    /// </summary>
    internal const int ShiftSlipFloor = 5;

    /// <summary>
    /// A word begun with Shift held one letter too long: two capitals, then lowercase only.
    /// "ВІтаю", "THanks". This is a typing slip, not camelCase. A field log had one user write every
    /// greeting this way, 16 of 16, and the five typed in the wrong layout were all refused as code
    /// identifiers (December 2026).
    /// </summary>
    public static bool IsShiftSlip(string core)
    {
        if (core.Length < ShiftSlipFloor || !char.IsUpper(core[0]) || !char.IsUpper(core[1])) return false;
        for (int i = 2; i < core.Length; i++)
            if (char.IsUpper(core[i])) return false;
        return true;
    }

    /// <summary>
    /// <paramref name="converted"/> with the slip's second capital lowered: "ВІтаю!" becomes
    /// "Вітаю!". Only for text that is being rewritten anyway. When the conversion changes no letter
    /// ("ЗНову", a Ukrainian word typed on the Russian layout: every one of its keys gives the same
    /// letter on both) the text comes back untouched, so that a change of layout alone does not turn
    /// into a rewrite, unless <paramref name="evenIfLayoutOnly"/>: that is the capital-correction
    /// setting, under which the user has asked for exactly that rewrite. Nothing is repaired under
    /// Caps Lock, where capitals mean nothing.
    /// </summary>
    public static string RepairingShiftSlip(string converted, string typed, bool capsLock,
                                            bool evenIfLayoutOnly = false)
    {
        if (capsLock) return converted;
        if (!evenIfLayoutOnly && converted.ToLowerInvariant() == typed.ToLowerInvariant()) return converted;
        return IsShiftSlip(LetterCore(converted)) ? LoweringSecondCapital(converted) : converted;
    }

    /// <summary>
    /// <paramref name="token"/> with the second letter of its letter core in lowercase. No questions
    /// asked: the caller has decided that the capital is a slip.
    /// </summary>
    public static string LoweringSecondCapital(string token)
    {
        int lo = 0, hi = token.Length;
        while (lo < hi && !char.IsLetter(token[lo])) lo++;
        while (hi > lo && !char.IsLetter(token[hi - 1])) hi--;
        if (hi - lo < 2) return token;
        var chars = token.ToCharArray();
        chars[lo + 1] = char.ToLowerInvariant(chars[lo + 1]);
        return new string(chars);
    }

    /// <summary>
    /// A word that was repaired when it was first shown stays repaired when a phrase correction
    /// renders it again from its keys, which still carry the Shift: "ВІтаю" must not come back.
    /// <paramref name="shown"/> is what is on screen now.
    /// </summary>
    public static string KeepingRepair(string rerendered, string shown)
    {
        var old = LetterCore(shown);
        if (old.Length < 2 || !char.IsUpper(old[0]) || char.IsUpper(old[1])) return rerendered;
        return IsShiftSlip(LetterCore(rerendered)) ? LoweringSecondCapital(rerendered) : rerendered;
    }

    /// <summary>The word's letter core: the string with leading/trailing non-letters trimmed.</summary>
    public static string LetterCore(string s)
    {
        int lo = 0, hi = s.Length;
        while (lo < hi && !char.IsLetter(s[lo])) lo++;
        while (hi > lo && !char.IsLetter(s[hi - 1])) hi--;
        return s.Substring(lo, hi - lo);
    }
}
