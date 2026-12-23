using Switcher3way.Core;
using Xunit;
using Kind = Switcher3way.Core.PhraseTracker.WordKind;

namespace Switcher3way.Core.Tests;

// Shares a collection with every class that reads or flips PhraseTracker's static measurement
// switches: xUnit runs classes in parallel, and a measurement that turns a rule off for a moment
// otherwise fails whichever tracker test happens to run during it.
[Collection("PhraseTracker switches")]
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

    // ---- a rescued word (windows-field-fixes-after-0-8-0)

    private static PhraseTracker MakeChecked(Dictionary<(int, string), string> renders,
                                             string[]? words = null, string[]? never = null) =>
        new((keys, layoutId) => renders.TryGetValue((keys[0].KeyCode, layoutId), out var s) ? s : null,
            isWord: (text, lang) => (words ?? Array.Empty<string>()).Contains($"{lang}:{text}"),
            neverConvert: (shown, rerendered) => (never ?? Array.Empty<string>()).Contains(shown)
                                                 || (never ?? Array.Empty<string>()).Contains(rerendered));

    [Fact]
    public void BuildCorrection_doesNotTurnARescuedNameBackIntoKeyboardMash()
    {
        // Field log, 8 December 2026: "Microsoft Store була" typed on the Ukrainian layout.
        // "Ьшскщіщае" was rescued to "Microsoft", and the correction that "була" started wrote
        // "Ьшскщіщае" back. No dictionary knows either form; the one on screen is the one to keep.
        var t = MakeChecked(new() { [(1, "uk")] = "Ьшскщіщае", [(3, "uk")] = "це" }, words: new[] { "uk:це" });
        t.Record(W(1), "Microsoft", 1, new Kind.Rescued("en"));
        t.Record(W(2), "Store", 1, new Kind.Neutral());
        Assert.Null(t.BuildCorrection("uk", "uk"));          // nothing else to correct: no correction at all

        t.Record(W(3), "wt", 1, new Kind.Defaulted("en"));   // a held word the correction does convert
        var c = t.BuildCorrection("uk", "uk");
        Assert.NotNull(c);
        Assert.Equal(2, c!.FirstIndex);                      // starts after the name, which is not touched
        Assert.Equal("wt ", c.OldSegment);
        Assert.Equal("це ", c.NewSegment);
    }

    [Fact]
    public void BuildCorrection_reproducesARescuedNameInsideTheSegment()
    {
        var t = MakeChecked(new() { [(1, "uk")] = "це", [(2, "uk")] = "Ьшскщіщае" }, words: new[] { "uk:це" });
        t.Record(W(1), "wt", 1, new Kind.Defaulted("en"));
        t.Record(W(2), "Microsoft", 1, new Kind.Rescued("en"));
        var c = t.BuildCorrection("uk", "uk");
        Assert.Equal("wt Microsoft ", c!.OldSegment);
        Assert.Equal("це Microsoft ", c.NewSegment);
        Assert.IsType<Kind.Rescued>(c.CorrectedWords[1].Kind);   // still a rescue, still weak evidence
    }

    [Fact]
    public void BuildCorrection_overturnsARescueWhenTheResultIsAWord()
    {
        // The shape said English; the phrase says Russian, and the Russian rendering is a real word.
        var t = MakeChecked(new() { [(1, "ru")] = "апка" }, words: new[] { "ru:апка" });
        t.Record(W(1), "fgrf", 1, new Kind.Rescued("en"));
        var c = t.BuildCorrection("ru", "ru");
        Assert.NotNull(c);
        Assert.Equal("апка ", c!.NewSegment);
        Assert.Equal(new Kind.Defaulted("ru"), c.CorrectedWords[0].Kind);
    }

    [Fact]
    public void BuildCorrection_withoutAWordCheck_leavesARescuedWordAlone()
    {
        var t = Make(new() { [(1, "ru")] = "апка" });
        t.Record(W(1), "fgrf", 1, new Kind.Rescued("en"));
        Assert.Null(t.BuildCorrection("ru", "ru"));
    }

    [Fact]
    public void ARescuedWordDoesNotLockThePhrase()
    {
        var t = Make(new());
        t.Record(W(1), "Microsoft", 1, new Kind.Rescued("en"));
        Assert.Null(t.LockedLang);
    }

    // ---- the exception list on held words

    [Fact]
    public void BuildCorrection_skipsAWordOnTheExceptionList_andConvertsTheRest()
    {
        // "on шт my" typed on the Ukrainian layout, with "шт" on the never-convert list.
        var renders = new Dictionary<(int, string), string> { [(1, "en")] = "on", [(2, "en")] = "in", [(3, "en")] = "my" };
        var t = MakeChecked(renders, never: new[] { "шт" });
        t.Record(W(1), "щт", 1, new Kind.Defaulted("uk"));
        t.Record(W(2), "шт", 1, new Kind.Defaulted("uk"));
        t.Record(W(3), "ьн", 1, new Kind.Defaulted("uk"));
        var c = t.BuildCorrection("en", "en");
        Assert.NotNull(c);
        Assert.Equal("щт шт ьн ", c!.OldSegment);
        Assert.Equal("on шт my ", c.NewSegment);
        Assert.Equal(new Kind.Defaulted("uk"), c.CorrectedWords[1].Kind);   // as it was: still not English
    }

    [Fact]
    public void BuildCorrection_startsAfterAListedWordAtTheFront()
    {
        var t = MakeChecked(new() { [(1, "en")] = "in", [(2, "en")] = "my" }, never: new[] { "шт" });
        t.Record(W(1), "шт", 1, new Kind.Defaulted("uk"));
        t.Record(W(2), "ьн", 1, new Kind.Defaulted("uk"));
        var c = t.BuildCorrection("en", "en");
        Assert.Equal(1, c!.FirstIndex);
        Assert.Equal("ьн ", c.OldSegment);
        Assert.Equal("my ", c.NewSegment);
    }

    [Fact]
    public void BuildCorrection_ofARunMadeOnlyOfListedWords_isNull()
    {
        // Nothing to rewrite, so the engine rewrites nothing and leaves the layout where it is.
        var t = MakeChecked(new() { [(1, "en")] = "in" }, never: new[] { "шт" });
        t.Record(W(1), "шт", 1, new Kind.Defaulted("uk"));
        t.Record(W(1), "шт", 1, new Kind.Defaulted("uk"));
        Assert.Null(t.BuildCorrection("en", "en"));
    }

    [Fact]
    public void BuildCorrection_theExceptionListAlsoMatchesTheConvertedForm()
    {
        // The list is asked both ways, as it is for a word converted on its own.
        var t = MakeChecked(new() { [(1, "en")] = "in" }, never: new[] { "in" });
        t.Record(W(1), "шт", 1, new Kind.Defaulted("uk"));
        Assert.Null(t.BuildCorrection("en", "en"));
    }

    // ---- held words follow an ambiguous conversion

    private static PhraseTracker HeldMake() => Make(new()
    {
        [(1, "uk")] = "бути", [(1, "ru")] = "бути",
        [(2, "uk")] = "з",    [(2, "ru")] = "з",
        [(3, "uk")] = "да",   [(3, "ru")] = "да",
    });

    [Fact]
    public void BuildHeldCorrection_carriesHeldWordsThatReadAsTheChosenLanguage()
    {
        var t = HeldMake();
        t.Record(W(1), ",enb", 1, new Kind.Defaulted("en"), heldReads: new[] { "uk", "ru" });
        t.Record(W(2), "p", 1, new Kind.Unrecognised("en"));
        var c = t.BuildHeldCorrection("uk", "uk");
        Assert.NotNull(c);
        Assert.Equal(",enb p ", c!.OldSegment);
        Assert.Equal("бути з ", c.NewSegment);
        t.Confirm(c, t.Generation);
        Assert.Null(t.LockedLang);
        Assert.Null(t.Words[0].HeldReads);
        Assert.NotNull(t.BuildCorrection("ru", "ru"));   // a later Russian-only word still takes the run
    }

    [Fact]
    public void BuildHeldCorrection_stopsAtAHeldWordThatReadsAsSomethingElse()
    {
        var t = HeldMake();
        t.Record(W(1), ",enb", 1, new Kind.Defaulted("en"), heldReads: new[] { "uk", "ru" });
        t.Record(W(3), "lf", 1, new Kind.Defaulted("en"), heldReads: new[] { "ru" });
        Assert.Null(t.BuildHeldCorrection("uk", "uk"));
        t.Record(W(1), ",enb", 1, new Kind.Defaulted("en"), heldReads: new[] { "uk", "ru" });
        Assert.Equal(",enb ", t.BuildHeldCorrection("uk", "uk")!.OldSegment);
    }

    [Fact]
    public void BuildHeldCorrection_leavesEverythingElseAlone()
    {
        var t = HeldMake();
        t.Record(W(2), "p", 1, new Kind.Unrecognised("en"));           // starts nothing
        t.Record(W(1), "бути", 1, new Kind.Defaulted("ru"));            // an earlier preference
        Assert.Null(t.BuildHeldCorrection("uk", "uk"));

        var locked = HeldMake();
        locked.Record(W(9), "hello", 1, new Kind.Locked("en"));
        locked.Record(W(1), ",enb", 1, new Kind.Defaulted("en"), heldReads: new[] { "uk", "ru" });
        Assert.Null(locked.BuildHeldCorrection("uk", "uk"));
    }

    [Fact]
    public void BuildCorrection_endsWithoutASpace_whenTheLastWordHasNoneAfterIt()
    {
        // Two short held words, the second one sent with Enter while the Enter is held back
        // (convert-a-word-sent-with-enter): there is no space after it on screen, so the segment
        // the rewrite erases and types must not count one.
        var t = Make(new() { [(1, "uk-layout")] = "як", [(2, "uk-layout")] = "ти" });
        t.Record(W(1), "zr", 1, new Kind.Defaulted("en"));
        t.Record(W(2), "nb", 0, new Kind.Defaulted("en"));
        var c = t.BuildCorrection("uk", "uk-layout");
        Assert.NotNull(c);
        Assert.Equal("zr nb", c!.OldSegment);
        Assert.Equal("як ти", c.NewSegment);
    }
}
