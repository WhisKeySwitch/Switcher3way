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
}
