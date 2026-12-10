using Switcher3way.Core;
using Xunit;
using Xunit.Abstractions;

namespace Switcher3way.Core.Tests;

/// <summary>
/// Every string the vowel-less held-word rule can convert on a Ukrainian or Russian layout,
/// classified once: a known abbreviation (it is in <see cref="VowelLessAbbreviations"/> and waits
/// for the phrase) or keyboard noise (it is in <c>Noise</c> below and may settle alone).
///
/// The rule converts a held word that reads as exactly one language and has no vowel of the typed
/// one. A word is only held when it is under four letters, and a reading under four letters only
/// counts when the word is on the short-word list. So the strings the rule can turn into English
/// are a closed set: each listed English short word, typed on the Cyrillic layout, with no vowel
/// there. That set is what this test walks. A fixture of sample abbreviations cannot do this job:
/// the rule read "0 of 76" against one that did not hold <c>шт</c>, and converted it 22 times in a
/// user's two days of logs.
///
/// A new English short word whose keys spell a vowel-less Cyrillic string fails this test by name:
/// decide which list it belongs in.
/// </summary>
public class VowelLessEnumerationTests
{
    private readonly ITestOutputHelper _out;
    public VowelLessEnumerationTests(ITestOutputHelper output) => _out = output;

    private const string Keys = "qwertyuiop[]asdfghjkl;'zxcvbnm,.";
    private static readonly Dictionary<string, (string Row, string Vowels)> Layouts = new()
    {
        ["uk"] = ("йцукенгшщзхїфівапролджєячсмитьбю", "аеєиіїоуюя"),
        ["ru"] = ("йцукенгшщзхъфывапролджэячсмитьбю", "аеёиоуыэюя"),
    };

    /// <summary>Not an abbreviation anybody writes: the rule may convert these alone.</summary>
    private const string CyrillicNoise = """
            вфн вшв вшк вщ вщп вщс гвз гз гкд гкш гч гш дфн дфц дщп дщц зк зкщ зрз зс
            зтп зфн зцв зшт зщз зь йф кгт кфт кфц кфь кшв кщц лп лшв ль мз мзт мфк мшф
            нщг ньд пгн пгш пзг пфз пщ рк рфв рш ршь рщц сгз сдш сзг сс сфк сфт сьв тзь
            тщ тщк тщц ф фв фвв фдд фзз фзш фкп фкь фпщ фтв фтн фш фшв фшк фшь фь црн
            црщ цфк цфн цшт цщт чьд ш шв шдд шз штш шщ шьп щ щгк щдв щк щл щр щт
            щцт щшд ьд ьн ьфз ьфн ьфс ьфт ьфч ьшв ьшт ьшч ьь
            """;

    // The two layouts differ only at keys no listed English short word uses for a consonant, so the
    // sets are the same today. Kept per language because that is a fact about the lists, not a rule.
    private static readonly Dictionary<string, string> Noise = new()
    {
        ["uk"] = CyrillicNoise,
        ["ru"] = CyrillicNoise,
    };

    /// <summary>The convertible strings of one layout: rendering → the English word it is the keys of.</summary>
    private static SortedDictionary<string, string> Convertible(string lang)
    {
        var (row, vowels) = Layouts[lang];
        var found = new SortedDictionary<string, string>(StringComparer.Ordinal);
        foreach (var word in ShortWords.Listed("en"))
        {
            var rendered = new string(word.Select(c => Keys.IndexOf(c) is var i and >= 0 ? row[i] : '?').ToArray());
            if (rendered.Contains('?') || rendered.Any(vowels.Contains)) continue;
            found[rendered] = word;
        }
        return found;
    }

    [Theory]
    [InlineData("uk")]
    [InlineData("ru")]
    public void Every_string_the_rule_can_convert_is_classified(string lang)
    {
        var all = Convertible(lang);
        var noise = Noise[lang].Split((char[]?)null, StringSplitOptions.RemoveEmptyEntries).ToHashSet();
        var abbreviations = all.Keys.Where(s => VowelLessAbbreviations.Contains(s, lang)).ToList();
        var unclassified = all.Where(kv => !noise.Contains(kv.Key) && !VowelLessAbbreviations.Contains(kv.Key, lang))
                              .Select(kv => $"{kv.Key} ({kv.Value})").ToList();
        var both = all.Keys.Where(s => noise.Contains(s) && VowelLessAbbreviations.Contains(s, lang)).ToList();
        var stale = noise.Where(s => !all.ContainsKey(s)).OrderBy(s => s, StringComparer.Ordinal).ToList();

        _out.WriteLine($"vowel-less enumeration [{lang}]: {all.Count} convertible strings, "
                       + $"{abbreviations.Count} held as abbreviations ({string.Join(" ", abbreviations)}), "
                       + $"{all.Count - abbreviations.Count} may settle alone");
        _out.WriteLine(string.Join(" ", all.Select(kv => $"{kv.Key}={kv.Value}")));

        Assert.True(unclassified.Count == 0, $"unclassified, abbreviation or noise? {string.Join(", ", unclassified)}");
        Assert.True(both.Count == 0, $"listed as an abbreviation and as noise: {string.Join(", ", both)}");
        Assert.True(stale.Count == 0, $"in the noise list but no longer convertible: {string.Join(", ", stale)}");
    }

    [Theory]
    [InlineData("uk")]
    [InlineData("ru")]
    public void A_listed_abbreviation_waits_and_noise_still_settles(string lang)
    {
        var vowels = Layouts[lang].Vowels;
        Winner[] En(string word) => new[] { new Winner("en", "en", word) };
        foreach (var abbreviation in new[] { "шт", "гл", "фт", "Шт" })
            Assert.False(NWayResolver.HeldWordSettlesAlone(abbreviation, En("x"), lang, vowels, enabled: true), abbreviation);
        Assert.True(NWayResolver.HeldWordSettlesAlone("щт", En("on"), lang, vowels, enabled: true), "щт is the keys of on");
        Assert.True(NWayResolver.HeldWordSettlesAlone("тщ", En("no"), lang, vowels, enabled: true), "тщ is the keys of no");
    }
}
