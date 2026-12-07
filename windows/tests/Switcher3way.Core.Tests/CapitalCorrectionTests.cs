using System.Text.RegularExpressions;
using Switcher3way.Core;
using Switcher3way.Dictionaries;
using Xunit;
using Xunit.Abstractions;
using Reason = Switcher3way.Core.CapitalCorrection.KeepReason;

namespace Switcher3way.Core.Tests;

/// <summary>
/// Two initial capitals in a word typed in the right layout
/// (openspec/changes/correct-two-initial-capitals).
/// </summary>
public class CapitalCorrectionTests
{
    private static readonly HunspellDictionaryValidator Real = new();
    private readonly ITestOutputHelper _out;
    public CapitalCorrectionTests(ITestOutputHelper output) => _out = output;

    private static CapitalCorrection.Verdict Decide(string typed, bool word = true, bool caps = false) =>
        CapitalCorrection.Decide(typed, word, caps);

    [Theory]
    [InlineData("ВІтаю!", "Вітаю!")]
    [InlineData("THanks", "Thanks")]
    [InlineData("ПРивет", "Привет")]
    [InlineData("(ВІтаю)", "(Вітаю)")]       // punctuation around the word is kept
    [InlineData("ЗДоров'я,", "Здоров'я,")]
    public void AWordBegunWithTwoCapitals_isCorrected(string typed, string expected) =>
        Assert.Equal(expected, Decide(typed).Corrected);

    [Theory]
    [InlineData("IDs")] [InlineData("PCs")] [InlineData("МВт")] [InlineData("OSes")] [InlineData("ГГц")]
    public void ShortWords_areAbbreviations(string typed) =>
        Assert.Equal(Reason.TooShort, Decide(typed).Kept);

    [Theory]
    [InlineData("HTTPs")] [InlineData("URLs")] [InlineData("MYvarName")] [InlineData("ВІТАЮ")]
    [InlineData("Вітаю")] [InlineData("вітаю")] [InlineData("ОК")] [InlineData("iPhone")]
    [InlineData("ВІтАю")] [InlineData("12")] [InlineData("")]
    public void OtherShapes_areNotThisRulesBusiness(string typed) =>
        Assert.False(Decide(typed).IsApplicable);

    [Theory]
    [InlineData("XYzzy")] [InlineData("ВОлодимир")]
    public void NotAWord_isLeftAlone(string typed) =>
        Assert.Equal(Reason.NotAWord, Decide(typed, word: false).Kept);

    [Theory]
    [InlineData("ВКонтакте")] [InlineData("ВКонтакті")] [InlineData("ЄСівський")] [InlineData("ЗСушниця")]
    [InlineData("XEmacs")] [InlineData("HBase")]
    [InlineData("ЄСівського")] [InlineData("ВКонтакту")] [InlineData("ЗСушниці")]   // inflected
    public void WordsCorrectlyWrittenWithTwoCapitals_areLeftAlone(string typed) =>
        Assert.Equal(Reason.WrittenThisWay, Decide(typed).Kept);

    [Fact]
    public void TheInflectionRule_doesNotSwallowOrdinaryWords()
    {
        Assert.False(TwoCapitalWords.Contains("вконтексті"));
        Assert.False(TwoCapitalWords.Contains("вітаю"));
    }

    [Fact]
    public void NothingUnderCapsLock() =>
        Assert.Equal(Reason.CapsLock, Decide("ВІтаю", caps: true).Kept);

    [Theory]
    [InlineData("ЗНову", "ЗНову", false, false, "ЗНову")]   // setting off: a layout change stays one
    [InlineData("ЗНову", "ЗНову", false, true, "Знову")]
    [InlineData("ЗНову", "ЗНову", true, true, "ЗНову")]     // Caps Lock
    [InlineData("Знову", "Знову", false, true, "Знову")]
    public void ALayoutOnlyConversion_isRepairedOnlyWhenTheSettingAsks(
        string converted, string typed, bool caps, bool setting, string expected) =>
        Assert.Equal(expected, SoftGates.RepairingShiftSlip(converted, typed, caps, setting));

    [Theory]
    [InlineData("ВЫтаю!", "Вітаю!", "Вытаю!")]   // repaired before: stays repaired
    [InlineData("ВЫтаю!", "ВІтаю!", "ВЫтаю!")]   // never repaired: stays as typed
    [InlineData("привет", "привіт", "привет")]
    [InlineData("IDs", "Шві", "IDs")]
    public void ARepair_survivesBeingRenderedAgain(string rerendered, string shown, string expected) =>
        Assert.Equal(expected, SoftGates.KeepingRepair(rerendered, shown));

    // ---- Against the real dictionaries -------------------------------------------------------

    private static string DictDir => Path.Combine(AppContext.BaseDirectory, "dict");

    /// <summary>
    /// Every entry of a bundled dictionary that is written with two initial capitals and is long
    /// enough for the rule must be on the leave-alone list.
    /// </summary>
    [Fact]
    public void EveryDictionaryWordOfThisShape_isOnTheList()
    {
        var found = new List<string>();
        foreach (var file in Directory.GetFiles(DictDir, "*.dic"))
            foreach (var line in File.ReadLines(file))
            {
                var word = line.Split('/')[0].Trim();
                if (word.Length == 0 || !word.All(char.IsLetter) || !SoftGates.IsShiftSlip(word)) continue;
                found.Add(word);
                Assert.True(TwoCapitalWords.Contains(word), $"{word} in {Path.GetFileName(file)} is not on the list");
            }
        _out.WriteLine($"two-capital words of 5+ letters in the bundled dictionaries: {found.Count} — {string.Join(" ", found)}");
        Assert.NotEmpty(found);
    }

    /// <summary>What Hunspell answers about case, recorded beside the macOS answers in the change's tasks.</summary>
    [Fact]
    public void WhatHunspellSaysAboutCase()
    {
        foreach (var (word, lang) in new[]
                 {
                     ("ВІтаю", "uk"), ("Вітаю", "uk"), ("вітаю", "uk"), ("THanks", "en"), ("Thanks", "en"),
                     ("ПРивет", "ru"), ("Привет", "ru"), ("IDs", "en"), ("МВт", "uk"), ("МВт", "ru"),
                     ("вконтакте", "uk"), ("ВКонтакте", "uk"), ("hbase", "en"), ("HBase", "en"),
                     ("єсівського", "uk"), ("ЄСівського", "uk"),
                 })
            _out.WriteLine($"hunspell: {word} [{lang}] {(Real.IsValidWord(word, lang) ? "accepted" : "rejected")}");
    }

    /// <summary>
    /// The rule over text full of identifiers: this repository's own sources and documents. Every
    /// token that has the shape and would be corrected is printed, to be read by a person; the bar
    /// is that none of them is something its author meant.
    /// </summary>
    [Fact]
    public void OverCodeAndDocuments_whatWouldBeCorrected()
    {
        var root = new DirectoryInfo(AppContext.BaseDirectory);
        while (root is not null && !Directory.Exists(Path.Combine(root.FullName, ".git"))) root = root.Parent;
        if (root is null) { _out.WriteLine("caps: no repository root — skipped"); return; }

        var exts = new HashSet<string> { ".swift", ".cs", ".md", ".py", ".ps1", ".xaml", ".json", ".txt", ".resw" };
        var token = new Regex(@"\p{L}+", RegexOptions.Compiled);
        int files = 0, tokens = 0, shaped = 0;
        var wouldCorrect = new SortedDictionary<string, int>();
        foreach (var path in Directory.EnumerateFiles(root.FullName, "*", SearchOption.AllDirectories))
        {
            if (!exts.Contains(Path.GetExtension(path))) continue;
            var rel = Path.GetRelativePath(root.FullName, path).Replace('\\', '/');
            if (rel.StartsWith(".git/") || rel.Contains("/bin/") || rel.Contains("/obj/") || rel.StartsWith(".build/")
                || rel.Contains("/dict/") || rel.Contains("CapitalCorrection") || rel.Contains("correct-two-initial-capitals")
                || rel.Contains("SoftGates")) continue;
            files++;
            foreach (Match m in token.Matches(File.ReadAllText(path)))
            {
                tokens++;
                var w = m.Value;
                if (!CapitalCorrection.HasTwoCapitalShape(w)) continue;
                shaped++;
                var lower = w.ToLowerInvariant();
                var langs = w[0] < 0x400 ? new[] { "en" } : new[] { "uk", "ru", "bg" };
                var isWord = langs.Any(l => Real.IsAvailable(l) && Real.IsValidWord(lower, l));
                if (CapitalCorrection.Decide(w, isWord, capsLock: false).Corrected is not null)
                    wouldCorrect[w] = wouldCorrect.GetValueOrDefault(w) + 1;
            }
        }
        _out.WriteLine($"caps over code and documents: {files} files, {tokens} tokens, {shaped} of the two-capital shape, "
                       + $"{wouldCorrect.Count} distinct would be corrected: "
                       + string.Join(" ", wouldCorrect.Select(kv => $"{kv.Key}×{kv.Value}")));
    }
}
