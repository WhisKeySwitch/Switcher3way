using Switcher3way.Core;
using Xunit;
using Kind = Switcher3way.Core.PhraseTracker.WordKind;

namespace Switcher3way.Core.Tests;

/// <summary>
/// openspec/changes/ukrainian-on-the-russian-layout: a word real in both Russian and Ukrainian with
/// different spellings ("мены"/"мені") does not lock the phrase, and follows the language the phrase
/// reads as alone. The phrase-level figures are <c>TypingSimulationTests.Sibling_pairs_baseline</c>.
/// </summary>
[Collection("PhraseTracker switches")]
public class SiblingPairTests
{
    private static readonly TypedKey[] AnyKeys = { new('a', false, false) };

    private static NWayResolver Resolver(string current, string ru, string uk, params (string Lang, string Word)[] words)
    {
        var sets = new Dictionary<string, HashSet<string>> { ["en"] = new(), ["uk"] = new(), ["ru"] = new() };
        foreach (var (lang, word) in words) sets[lang].Add(word);
        var dict = new FakeDict(new[] { "en", "uk", "ru" }, sets);
        var cat = new FakeCatalog(new() { new("en", "en"), new("uk", "uk"), new("ru", "ru") }, current,
                                  new() { ["en"] = "x", ["uk"] = uk, ["ru"] = ru });
        return new NWayResolver(cat, dict, new FakeAlways());
    }

    private static T With<T>(bool ukOnRu, bool ruOnUk, Func<T> f)
    {
        var was = (NWayResolver.SiblingPairsUkOnRu, NWayResolver.SiblingPairsRuOnUk);
        try { NWayResolver.SiblingPairsUkOnRu = ukOnRu; NWayResolver.SiblingPairsRuOnUk = ruOnUk; return f(); }
        finally { (NWayResolver.SiblingPairsUkOnRu, NWayResolver.SiblingPairsRuOnUk) = was; }
    }

    private static readonly Outcome.Keep Valid = new(KeepReason.ValidInCurrent);

    [Fact]
    public void With_the_rule_off_a_word_real_in_both_locks_as_before()
    {
        var r = Resolver("ru", ru: "мены", uk: "мені", ("ru", "мены"), ("uk", "мені"));
        Assert.Equal(new Kind.Locked("ru"), With(false, false, () => r.KeptKind(AnyKeys, Valid, "мены", "ru")));
        // The other direction's switch does not touch this one.
        Assert.Equal(new Kind.Locked("ru"), With(false, true, () => r.KeptKind(AnyKeys, Valid, "мены", "ru")));
    }

    [Fact]
    public void A_word_real_in_both_with_different_spellings_is_a_sibling_pair()
    {
        var r = Resolver("ru", ru: "мены", uk: "мені", ("ru", "мены"), ("uk", "мені"));
        Assert.Equal(new Kind.SiblingPair("ru", "uk"), With(true, false, () => r.KeptKind(AnyKeys, Valid, "мены", "ru")));
    }

    [Fact]
    public void The_mirror_is_a_sibling_pair_only_under_its_own_switch()
    {
        var r = Resolver("uk", ru: "сыном", uk: "сіном", ("ru", "сыном"), ("uk", "сіном"));
        Assert.Equal(new Kind.Locked("uk"), With(true, false, () => r.KeptKind(AnyKeys, Valid, "сіном", "uk")));
        Assert.Equal(new Kind.SiblingPair("uk", "ru"), With(false, true, () => r.KeptKind(AnyKeys, Valid, "сіном", "uk")));
    }

    [Fact]
    public void A_word_spelled_the_same_and_real_in_both_is_no_evidence()
    {
        var r = Resolver("ru", ru: "так", uk: "так", ("ru", "так"), ("uk", "так"));
        Assert.Equal(new Kind.Neutral(), With(true, true, () => r.KeptKind(AnyKeys, Valid, "так", "ru")));
    }

    [Fact]
    public void A_word_real_only_where_it_was_typed_still_locks()
    {
        var r = Resolver("ru", ru: "обломала", uk: "обломала", ("ru", "обломала"));
        Assert.Equal(new Kind.Locked("ru"), With(true, true, () => r.KeptKind(AnyKeys, Valid, "обломала", "ru")));
    }

    [Fact]
    public void A_same_text_word_real_only_in_the_sibling_locks_to_the_sibling()
    {
        var r = Resolver("ru", ru: "прогулянку", uk: "прогулянку", ("uk", "прогулянку"));
        var keep = new Outcome.Keep(KeepReason.SameTextUncorroborated) { WouldBe = new Winner("uk", "uk", "прогулянку") };
        Assert.Equal(new Kind.Locked("uk"), With(true, false, () => r.KeptKind(AnyKeys, keep, "прогулянку", "ru")));
        Assert.Equal(new Kind.KeptAsTypo("uk", true), With(false, false, () => r.KeptKind(AnyKeys, keep, "прогулянку", "ru")));
    }

    // ---------------------------------------------------------------- the correction

    private static TypedKey[] W(int code) => new[] { new TypedKey(code, false, false) };

    private static PhraseTracker Tracker(Dictionary<(int, string), string> renders) =>
        new((keys, layoutId) => renders.TryGetValue((keys[0].KeyCode, layoutId), out var s) ? s : null);

    [Fact]
    public void The_field_case_converts_the_pair_when_the_phrase_reads_as_Ukrainian()
    {
        var t = Tracker(new() { [(3, "uk")] = "мені" });
        t.Record(W(1), "так", 1, new Kind.Neutral());
        t.Record(W(2), "обламала", 1, new Kind.Locked("uk"));
        t.Record(W(3), "мены", 1, new Kind.SiblingPair("ru", "uk"));
        var c = t.BuildSiblingCorrection("uk", "uk");
        Assert.NotNull(c);
        Assert.Equal("мены ", c!.OldSegment);
        Assert.Equal("мені ", c.NewSegment);
        Assert.Null(t.BuildSiblingCorrection("ru", "ru"));
    }

    [Fact]
    public void A_pair_typed_before_the_evidence_is_corrected_with_it()
    {
        var t = Tracker(new() { [(1, "uk")] = "мені" });
        t.Record(W(1), "мены", 1, new Kind.SiblingPair("ru", "uk"));
        Assert.Null(t.BuildSiblingCorrection("uk", "uk"));
        t.Record(W(2), "прогулянку", 1, new Kind.Locked("uk"));
        var c = t.BuildSiblingCorrection("uk", "uk");
        Assert.Equal("мені прогулянку ", c!.NewSegment);
    }

    [Fact]
    public void A_phrase_with_evidence_for_both_moves_nothing()
    {
        var t = Tracker(new() { [(3, "uk")] = "мені", [(3, "ru")] = "мены" });
        t.Record(W(1), "да", 1, new Kind.Locked("ru"));
        t.Record(W(2), "прогулянку", 1, new Kind.Locked("uk"));
        t.Record(W(3), "мены", 1, new Kind.SiblingPair("ru", "uk"));
        Assert.Null(t.BuildSiblingCorrection("uk", "uk"));
        Assert.Null(t.BuildSiblingCorrection("ru", "ru"));
    }

    [Fact]
    public void A_phrase_with_no_evidence_for_the_sibling_moves_nothing()
    {
        var t = Tracker(new() { [(2, "uk")] = "мені" });
        t.Record(W(1), "так", 1, new Kind.Neutral());
        t.Record(W(2), "мены", 1, new Kind.SiblingPair("ru", "uk"));
        Assert.Null(t.BuildSiblingCorrection("uk", "uk"));
    }

    [Fact]
    public void A_converted_word_carries_the_pairs_before_it()
    {
        var t = Tracker(new() { [(1, "uk")] = "мені" });
        t.Record(W(1), "мены", 1, new Kind.SiblingPair("ru", "uk"));
        // Without the word being converted counted as evidence, there is nothing to correct.
        Assert.Null(t.BuildCorrection("uk", "uk"));
        var c = t.BuildCorrection("uk", "uk", currentLocks: true);
        Assert.Equal("мені ", c!.NewSegment);
    }
}
