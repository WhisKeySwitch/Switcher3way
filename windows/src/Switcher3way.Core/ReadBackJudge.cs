namespace Switcher3way.Core;

/// <summary>
/// Pure text questions the Windows rewrite asks about a read-back, kept here so they can be tested
/// without a window to read. The rewrite (<c>TextRewriter.Verify</c>) reads the text before the
/// caret after it has typed, and must tell a reader that shows the present from one that is behind
/// the screen. A browser's accessibility tree runs behind on a page that does work per keystroke,
/// and what it shows on the way is a moment of the rewrite, not its result.
/// </summary>
public static class ReadBackJudge
{
    /// <summary>Do the two readings end in the same text, over the length they share? A reader
    /// that shows the same thing before and after a rewrite has not followed it.</summary>
    public static bool SameTail(string a, string b)
    {
        int n = Math.Min(a.Length, b.Length);
        return n > 0 && string.CompareOrdinal(a, a.Length - n, b, b.Length - n, n) == 0;
    }

    /// <summary>
    /// Is this reading a moment of the rewrite itself: the text that preceded the word
    /// (<paramref name="prefix"/>), followed by the old word with some of its end erased, or by the
    /// start of the new one? A reader that is behind shows exactly these on its way to the present.
    /// A replacement that landed with a letter missing in the middle, or beside the old text, is
    /// none of them, and neither is the finished rewrite.
    /// </summary>
    public static bool IsPassing(string landed, string prefix, string original, string replacement)
    {
        for (int m = 0; m < original.Length; m++)
        {
            var state = prefix + original[..m];
            if (state.Length > 0 && landed.EndsWith(state, StringComparison.Ordinal)) return true;
        }
        for (int j = 0; j < replacement.Length; j++)
        {
            var state = prefix + replacement[..j];
            if (state.Length > 0 && landed.EndsWith(state, StringComparison.Ordinal)) return true;
        }
        return false;
    }

    /// <summary>
    /// The end of <paramref name="screen"/> that stands for <paramref name="typed"/>, or null when
    /// the screen does not end with what was typed.
    ///
    /// An application can change text as it is typed, and that is not a rewrite that failed. Word
    /// capitalises the first letter of a sentence, of a day's name and of a lone "i" when the word
    /// ends, and turns a straight apostrophe into a typographic one. So "привіт " typed by the app
    /// read back as "Привіт ", an exact comparison called it a mismatch, and the wrong-layout text
    /// was typed back: every sentence-initial word in a short Word document, and every word with
    /// an apostrophe anywhere (measured December 2026, the figures are in
    /// openspec/changes/accept-word-capitalising-the-rewrite).
    ///
    /// Two differences are accepted, each one character for one character, so the caret arithmetic
    /// is untouched:
    /// <list type="bullet">
    /// <item>a lowercase letter at the start of a word in <paramref name="typed"/> that reads as
    /// its capital;</item>
    /// <item>a straight apostrophe in <paramref name="typed"/> that reads as U+2019 or U+2018.</item>
    /// </list>
    /// Nothing else. An interior letter in another case is still a difference, which is what keeps
    /// the two-capitals correction ("ВІтаю" to "Вітаю") verified; so is a capital that was typed
    /// and reads as lowercase, and the letter after an apostrophe is not the start of a word.
    /// </summary>
    public static string? TailAsTyped(string screen, string typed)
    {
        int n = typed.Length;
        if (screen.Length < n) return null;
        int start = screen.Length - n;
        for (int i = 0; i < n; i++)
        {
            char s = screen[start + i], t = typed[i];
            if (s == t) continue;
            if (t == '\'' && (s == '\u2019' || s == '\u2018')) continue;
            if (StartsAWord(typed, i) && char.IsLower(t) && s == char.ToUpperInvariant(t)) continue;
            return null;
        }
        return screen[start..];
    }

    /// <summary><paramref name="screen"/> with its end written as <paramref name="typed"/>, when
    /// it stands for it (<see cref="TailAsTyped"/>); otherwise unchanged. After this the ordinal
    /// comparisons of a read-back see the text the app typed.</summary>
    public static string AsTyped(string screen, string typed) =>
        typed.Length > 0 && TailAsTyped(screen, typed) is not null ? screen[..^typed.Length] + typed : screen;

    private static bool StartsAWord(string text, int i)
    {
        if (!char.IsLetter(text[i])) return false;
        if (i == 0) return true;
        char p = text[i - 1];
        return !(char.IsLetterOrDigit(p) || p == '\'' || p == '\u2019' || p == '\u2018' || p == '\u02BC');
    }
}
