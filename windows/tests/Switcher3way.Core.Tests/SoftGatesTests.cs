using Switcher3way.Core;
using Xunit;

namespace Switcher3way.Core.Tests;

public class SoftGatesTests
{
    [Theory]
    [InlineData("привет", true)]   // normal word
    [InlineData("hi", true)]       // 2-letter minimum met
    [InlineData("я", false)]       // single letter — too ambiguous
    [InlineData("a", false)]
    [InlineData("", false)]
    [InlineData("ab1", false)]     // contains a digit
    [InlineData("db,fx", false)]   // contains punctuation (a raw render, not a letter core)
    [InlineData("USB", false)]     // all-caps acronym
    [InlineData("camelCase", false)] // internal capital → code identifier
    [InlineData("PascalCase", false)]
    public void PassesSoftGates_capsOff(string typed, bool expected) =>
        Assert.Equal(expected, SoftGates.PassesSoftGates(typed, capsLock: false));

    // A Shift held one letter too long. One user in a field log wrote every greeting as "ВІтаю";
    // in the wrong layout it was vetoed as a code identifier five times out of five.
    [Theory]
    [InlineData("ВІтаю", true)]
    [InlineData("THanks", true)]
    [InlineData("ЗДоров'я", true)]
    [InlineData("IDs", false)]      // plurals of abbreviations and units keep the veto:
    [InlineData("ШВы", false)]      // "IDs" on a Russian layout is this real word
    [InlineData("URLs", false)]
    [InlineData("МВт", false)]
    [InlineData("HTTPs", false)]    // a capital after the second letter is still code
    [InlineData("ВІтАю", false)]
    public void TwoLeadingCapitals_areASlipOnlyInALongEnoughWord(string typed, bool expected) =>
        Assert.Equal(expected, SoftGates.PassesSoftGates(typed, capsLock: false));

    [Theory]
    [InlineData("ВІтаю!", "ВЫтаю!", false, "Вітаю!")]
    [InlineData("(ВІтаю", "9DSnf.", false, "(Вітаю")]
    [InlineData("Вітаю", "Dsnf.", false, "Вітаю")]      // nothing to repair
    [InlineData("ШВы", "IDs", false, "ШВы")]
    [InlineData("ЗНову", "ЗНову", false, "ЗНову")]      // layout-only: must not become a rewrite
    [InlineData("ВІтаю", "DSnf.", true, "ВІтаю")]       // Caps Lock: capitals mean nothing
    public void RepairingShiftSlip_lowersTheSecondCapital(string converted, string typed, bool caps, string expected) =>
        Assert.Equal(expected, SoftGates.RepairingShiftSlip(converted, typed, caps));

    [Fact]
    public void MixedLatinCyrillic_isRejected() =>
        Assert.False(SoftGates.PassesSoftGates("pривет", capsLock: false)); // Latin p + Cyrillic

    [Fact]
    public void AllCaps_allowed_underCapsLock()
    {
        // Under Caps Lock, all-caps and camelCase vetoes are suppressed (everything is uppercase).
        Assert.False(SoftGates.PassesSoftGates("ПРИВЕТ", capsLock: false));
        Assert.True(SoftGates.PassesSoftGates("ПРИВЕТ", capsLock: true));
    }

    [Theory]
    [InlineData("привет", "привет")]     // nothing to trim
    [InlineData("(привет)", "привет")]   // edge punctuation trimmed
    [InlineData("привет!", "привет")]
    [InlineData("«там»", "там")]
    [InlineData("db,fxnt", "db,fxnt")]   // INTERNAL punctuation is kept (only edges trimmed)
    [InlineData("...", "")]              // no letters
    public void LetterCore_trimsEdgesOnly(string input, string expected) =>
        Assert.Equal(expected, SoftGates.LetterCore(input));
}
