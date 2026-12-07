using Switcher3way.Core;
using Xunit;
using Kind = Switcher3way.Core.PhraseTracker.WordKind;

namespace Switcher3way.Core.Tests;

public class PhraseTrackerTests
{
    // One-key words; the render func maps (first keycode, layoutId) → rendered text.
    private static TypedKey[] W(int code) => new[] { new TypedKey(code, false, false) };

    private static PhraseTracker Make(Dictionary<(int, string), string> renders) =>
        new((keys, layoutId) => renders.TryGetValue((keys[0].KeyCode, layoutId), out var s) ? s : null);

    [Fact]
    public void LockedLang_reflectsFirstLockedWord()
    {
        var t = Make(new());
        t.Record(W(1), "дом", 1, new Kind.Neutral());
        Assert.Null(t.LockedLang);
        t.Record(W(2), "привет", 1, new Kind.Locked("ru"));
        Assert.Equal("ru", t.LockedLang);
    }

    [Fact]
    public void BuildCorrection_keepsARepairedCapital()
    {
        // The word was converted and repaired to "Вітаю"; its keys still carry the Shift, so the
        // renderer gives two capitals again. The correction must not bring them back.
        var t = Make(new() { [(1, "ru-layout")] = "ВЫтаю" });
        t.Record(W(1), "Вітаю", 1, new Kind.Defaulted("uk"));
        var c = t.BuildCorrection("ru", "ru-layout");
        Assert.NotNull(c);
        Assert.Equal("Вытаю ", c!.NewSegment);
    }

    [Fact]
    public void BuildCorrection_goesBackForAWordKeptAsATypo()
    {
        // "привіт" typed on the Russian layout is "привыт", kept as a typo of Russian "привык". The
        // next word settles the phrase as Ukrainian: the correction starts at the kept word.
        var t = Make(new() { [(1, "uk-layout")] = "привіт" });
        t.Record(W(1), "привыт", 1, new Kind.KeptAsTypo("uk"));
        var c = t.BuildCorrection("uk", "uk-layout");
        Assert.NotNull(c);
        Assert.Equal(0, c!.FirstIndex);
        Assert.Equal("привыт ", c.OldSegment);
        Assert.Equal("привіт ", c.NewSegment);
    }

    [Fact]
    public void BuildCorrection_leavesAKeptTypoAlone_towardAnotherLanguage()
    {
        // It read as Ukrainian. A phrase that settles as English says nothing about it.
        var t = Make(new() { [(1, "en-layout")] = "ghbdsn" });
        t.Record(W(1), "привыт", 1, new Kind.KeptAsTypo("uk"));
        Assert.Null(t.BuildCorrection("en", "en-layout"));
    }

    [Fact]
    public void BuildCorrection_leavesAKeptTypoAlone_whenTheLayoutsOwnLanguageLockedThePhrase()
    {
        // A real Russian word before or after it means the writer is typing Russian, and the kept
        // word was a typo after all.
        var t = Make(new() { [(2, "uk-layout")] = "привіт" });
        t.Record(W(1), "сегодня", 1, new Kind.Locked("ru"));
        t.Record(W(2), "привыт", 1, new Kind.KeptAsTypo("uk"));
        Assert.Null(t.BuildCorrection("uk", "uk-layout"));
    }

    [Fact]
    public void BuildCorrection_reConvertsEarlierDefaultedWord()
    {
        // Word defaulted to uk; a later ru-only word disambiguates → re-render the uk word into ru.
        var t = Make(new() { [(1, "ru-layout")] = "добрэ" });
        t.Record(W(1), "добре", 1, new Kind.Defaulted("uk"));
        var c = t.BuildCorrection("ru", "ru-layout");
        Assert.NotNull(c);
        Assert.Equal(0, c!.FirstIndex);
        Assert.Equal("добре ", c.OldSegment);
        Assert.Equal("добрэ ", c.NewSegment); // re-rendered into ru, trailing space preserved
    }

    [Fact]
    public void BuildCorrection_neutralWordsReproducedVerbatim()
    {
        var t = Make(new() { [(2, "ru-layout")] = "добрэ" });
        t.Record(W(1), "он", 1, new Kind.Neutral());        // typed correctly, kept
        t.Record(W(2), "добре", 1, new Kind.Defaulted("uk"));
        var c = t.BuildCorrection("ru", "ru-layout");
        Assert.NotNull(c);
        Assert.Equal(1, c!.FirstIndex);                     // starts at the first defaulted-other word
        Assert.Equal("добре ", c.OldSegment);
        Assert.Equal("добрэ ", c.NewSegment);
    }

    [Fact]
    public void BuildCorrection_unrecognisedWordsInsideTheSegmentConvert()
    {
        // Field log 2026-11-13: Ukrainian typed on the English layout, `Wt dct? xbv z`. The held words
        // converted and `xbv z` (чим я — not a word anywhere, and a lone letter) stayed in Latin.
        var t = Make(new() { [(1, "uk")] = "Це", [(2, "uk")] = "все,", [(3, "uk")] = "чим", [(4, "uk")] = "я" });
        t.Record(W(1), "Wt", 1, new Kind.Defaulted("en"));
        t.Record(W(2), "dct?", 1, new Kind.Defaulted("en"));
        t.Record(W(3), "xbv", 1, new Kind.Unrecognised("en"));
        t.Record(W(4), "z", 1, new Kind.Unrecognised("en"));
        var c = t.BuildCorrection("uk", "uk");
        Assert.NotNull(c);
        Assert.Equal("Wt dct? xbv z ", c!.OldSegment);
        Assert.Equal("Це все, чим я ", c.NewSegment);
    }

    [Fact]
    public void BuildCorrection_unrecognisedWordDoesNotStartOne()
    {
        // A lone English typo before a Ukrainian word stays as typed.
        var t = Make(new() { [(1, "uk")] = "Учсрфтау", [(2, "uk")] = "Це" });
        t.Record(W(1), "Exchanfe", 1, new Kind.Unrecognised("en"));
        Assert.Null(t.BuildCorrection("uk", "uk"));
        t.Record(W(2), "Wt", 1, new Kind.Defaulted("en"));
        var c = t.BuildCorrection("uk", "uk");
        Assert.Equal(1, c!.FirstIndex);
        Assert.Equal("Wt ", c.OldSegment);
    }

    [Fact]
    public void BuildCorrection_contradictoryLock_returnsNull()
    {
        var t = Make(new() { [(2, "ru-layout")] = "x" });
        t.Record(W(1), "тест", 1, new Kind.Locked("uk"));   // phrase locked to uk
        t.Record(W(2), "добре", 1, new Kind.Defaulted("uk"));
        Assert.Null(t.BuildCorrection("ru", "ru-layout"));  // can't correct toward ru
    }

    [Fact]
    public void BuildCorrection_nothingDefaultedToOther_returnsNull()
    {
        var t = Make(new());
        t.Record(W(1), "он", 1, new Kind.Neutral());
        t.Record(W(2), "добре", 1, new Kind.Defaulted("ru")); // already ru
        Assert.Null(t.BuildCorrection("ru", "ru-layout"));
    }

    [Fact]
    public void BuildCorrection_overLengthCap_returnsNull()
    {
        var t = Make(new() { [(1, "ru-layout")] = "x" });
        t.Record(W(1), new string('a', PhraseTracker.MaxCorrectionLength + 1), 1, new Kind.Defaulted("uk"));
        Assert.Null(t.BuildCorrection("ru", "ru-layout"));
    }

    [Fact]
    public void Record_withStaleGeneration_isDropped()
    {
        var t = Make(new());
        int gen = t.Generation;
        t.Reset(); // bumps generation
        t.Record(W(1), "x", 1, new Kind.Neutral(), ifGeneration: gen);
        Assert.Empty(t.Words);
    }

    [Fact]
    public void Confirm_updatesMemoryToCorrectedWords()
    {
        var t = Make(new() { [(1, "ru-layout")] = "добрэ" });
        t.Record(W(1), "добре", 1, new Kind.Defaulted("uk"));
        int gen = t.Generation;
        var c = t.BuildCorrection("ru", "ru-layout")!;
        t.Confirm(c, gen);
        Assert.Equal("добрэ", t.Words[0].ShownText);
        Assert.Equal("ru", Assert.IsType<Kind.Defaulted>(t.Words[0].Kind).Lang);
    }

    [Fact]
    public void NoteExtraSpace_incrementsLastWordSpaces()
    {
        var t = Make(new());
        t.Record(W(1), "он", 1, new Kind.Neutral());
        t.NoteExtraSpace();
        Assert.Equal(2, t.Words[0].SpacesAfter);
    }
}
