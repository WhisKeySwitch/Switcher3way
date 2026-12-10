using Switcher3way.Core;
using Switcher3way.Dictionaries;
using Xunit;
using Xunit.Abstractions;

namespace Switcher3way.Core.Tests;

/// <summary>
/// The vowel-less held-word rule against legitimate vowel-less abbreviations, with the REAL
/// Hunspell dictionaries.
///
/// This used to be the rule's admission test: "0 of 76 converted". It is no longer evidence of
/// anything on its own. The fixture below is now also the production table
/// (<see cref="VowelLessAbbreviations"/>) that the rule consults, so none of these can convert, by
/// construction. What the test still checks is the wiring: every fixture token is in the table, and
/// the rule run end to end through the resolver leaves each one alone. The evidence that the rule
/// converts no real abbreviation is <c>VowelLessEnumerationTests</c>, which walks every string the
/// rule can convert. This fixture missed <c>шт</c>; that test cannot.
/// </summary>
public class VowelLessHeldWordTests
{
    private readonly ITestOutputHelper _out;
    public VowelLessHeldWordTests(ITestOutputHelper output) => _out = output;

    private static readonly HunspellDictionaryValidator Real = new();

    private const string KeysRow = "qwertyuiop[]asdfghjkl;'zxcvbnm,.";
    private const string Uk      = "йцукенгшщзхїфівапролджєячсмитьбю";
    private const string Ru      = "йцукенгшщзхъфывапролджэячсмитьбю";

    /// <summary>Legitimate vowel-less tokens people type as themselves — the counter-examples.</summary>
    private static readonly Dictionary<string, string[]> Fixture = new()
    {
        ["uk"] = new[] { "хз", "пн", "вт", "ср", "чт", "пт", "сб", "нд", "тд", "тп", "др", "мб", "млн", "грн",
                         "смс", "тчк", "тг", "тк", "кг", "км", "мм", "см", "мс", "тб", "гб" },
        ["ru"] = new[] { "хз", "пн", "вт", "ср", "чт", "пт", "сб", "вс", "тд", "тп", "др", "мб", "млн", "грн",
                         "смс", "тчк", "тг", "тк", "кг", "км", "мм", "см", "мс", "тб", "гб" },
        ["en"] = new[] { "msg", "pwd", "cmd", "src", "dst", "tbd", "btw", "thx", "pls", "rn", "ty", "np",
                         "gg", "brb", "gtg", "tl", "dr", "hr", "mr", "mrs", "st", "pm", "km", "kg", "mm", "px" },
    };

    private sealed class RowCatalog : ILayoutCatalog
    {
        public string Current = "en";
        private static readonly List<Layout> L = new() { new Layout("en", "en"), new Layout("ru", "ru"), new Layout("uk", "uk") };
        public IReadOnlyList<Layout> InstalledLayouts() => L;
        public string CurrentLayoutId() => Current;
        public string? Render(IReadOnlyList<TypedKey> keys, Layout layout)
        {
            var sb = new System.Text.StringBuilder();
            foreach (var k in keys)
            {
                int i = KeysRow.IndexOf((char)k.KeyCode);
                if (i < 0) return null;
                sb.Append(layout.Id switch { "uk" => Uk[i], "ru" => Ru[i], _ => KeysRow[i] });
            }
            return sb.ToString();
        }
    }

    private static List<TypedKey>? KeysFor(string word, string lang)
    {
        var row = lang switch { "uk" => Uk, "ru" => Ru, _ => KeysRow };
        var keys = new List<TypedKey>();
        foreach (var ch in word)
        {
            int i = row.IndexOf(ch);
            if (i < 0) return null;
            keys.Add(new TypedKey(KeysRow[i], Shift: false, Caps: false));
        }
        return keys;
    }

    [Fact]
    public void TheRuleConvertsNoLegitimateAbbreviation()
    {
        var catalog = new RowCatalog();
        var resolver = new NWayResolver(catalog, Real, new FakeAlways());
        int measured = 0;
        var wouldConvert = new List<string>();
        foreach (var (lang, tokens) in Fixture.OrderBy(kv => kv.Key))
        {
            if (!Real.IsAvailable(lang)) continue;
            catalog.Current = lang;
            foreach (var token in tokens)
            {
                var keys = KeysFor(token, lang);
                if (keys is null) continue;
                measured++;
                if (resolver.Evaluate(keys, capsLock: false) is Outcome.Defer d &&
                    NWayResolver.HeldWordSettlesAlone(d.Original, d.Winners, lang, Real.Vowels(lang), enabled: true))
                    wouldConvert.Add($"{lang}:{token}->{d.Winners[0].Converted} [{d.Winners[0].Lang}]");
            }
        }
        // History on this port: 8/76 on 2026-09-08, then 0/76 once the short-word allow-list removed
        // the junk winners (смс→cvc, тг→nu, мс→vc, ср→ch, вс→dc, src→ікс, rn→кт, tl→ед). Since
        // December 2026 the tokens are in the production table and zero is true by construction.
        _out.WriteLine($"vowel-less rule: {wouldConvert.Count}/{measured} listed abbreviations would convert (zero by construction): {string.Join(", ", wouldConvert)}");
        foreach (var (lang, tokens) in Fixture)
            foreach (var token in tokens)
                Assert.True(VowelLessAbbreviations.Contains(token, lang), $"{lang}:{token} is not in the production table");
        if (measured == 0) return;   // no dictionaries on this machine — nothing measured
        Assert.Empty(wouldConvert);
    }

    /// <summary>The field case: "шт" typed on its own. Held like any short word, and it stays held.
    /// "щт", the keys of "on", is still noise and still settles.</summary>
    [Theory]
    [InlineData("uk")]
    [InlineData("ru")]
    public void An_abbreviation_typed_alone_is_held_and_noise_still_settles(string lang)
    {
        if (!Real.IsAvailable(lang) || !Real.IsAvailable("en")) return;
        var catalog = new RowCatalog { Current = lang };
        var resolver = new NWayResolver(catalog, Real, new FakeAlways());

        var unit = Assert.IsType<Outcome.Defer>(resolver.Evaluate(KeysFor("шт", lang)!, capsLock: false));
        Assert.Equal("in", Assert.Single(unit.Winners).Converted);
        Assert.False(NWayResolver.HeldWordSettlesAlone(unit.Original, unit.Winners, lang, Real.Vowels(lang)));

        var noise = Assert.IsType<Outcome.Defer>(resolver.Evaluate(KeysFor("щт", lang)!, capsLock: false));
        Assert.Equal("on", Assert.Single(noise.Winners).Converted);
        Assert.True(NWayResolver.HeldWordSettlesAlone(noise.Original, noise.Winners, lang, Real.Vowels(lang)));
    }
}
