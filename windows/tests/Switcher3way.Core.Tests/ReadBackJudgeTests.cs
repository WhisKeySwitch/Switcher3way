using Switcher3way.Core;
using Xunit;

namespace Switcher3way.Core.Tests;

/// <summary>
/// The readings below are from the debug log of a reproduction, December 2026: a multi-line box in
/// Chrome and Edge on a page that rebuilds 200 elements per keystroke, where the accessibility tree
/// ran 200 to 500 ms behind the field. The page's own record showed the conversion in the field
/// while the reader showed these, and the rewrite then "repaired" it away.
/// </summary>
public class ReadBackJudgeTests
{
    // "ajnj/ " being replaced with "фото. " after ", zr yf ".
    private const string Prefix = ", zr yf ", Original = "ajnj/ ", Replacement = "фото. ";

    [Theory]
    [InlineData(", zr yf ")]            // erased, nothing typed yet
    [InlineData("н, zr yf ajn")]        // the old word half erased
    [InlineData("тан, zr yf ф")]        // the first new letter
    [InlineData(", zr yf фото.")]       // all but the final space
    public void A_moment_of_the_rewrite_is_passing(string landed) =>
        Assert.True(ReadBackJudge.IsPassing(landed, Prefix, Original, Replacement));

    [Theory]
    [InlineData(", zr yf фото. ")]              // the finished rewrite: for the comparison, not for this
    [InlineData(", zr yf ajnj/ ")]              // the untouched original: that is "unchanged", asked separately
    [InlineData(", zr yf фоо. ")]               // a letter dropped in the middle
    [InlineData("yf ajnj/ фото. ")]             // the new text beside the old
    [InlineData("something else entirely")]
    public void A_wrong_result_is_not_passing(string landed) =>
        Assert.False(ReadBackJudge.IsPassing(landed, Prefix, Original, Replacement));

    [Fact]
    public void With_no_text_before_the_word_an_empty_state_matches_nothing()
    {
        // At the very start of a field the prefix is empty. "Erased, nothing typed" is then the empty
        // string, which every reading ends with; it must not make every reading a passing one.
        Assert.False(ReadBackJudge.IsPassing("zzzzzz", "", "ghbdsn ", "привіт "));
        Assert.True(ReadBackJudge.IsPassing("ghb", "", "ghbdsn ", "привіт "));
        Assert.True(ReadBackJudge.IsPassing("при", "", "ghbdsn ", "привіт "));
    }

    [Fact]
    public void SameTail_compares_the_shared_length()
    {
        Assert.True(ReadBackJudge.SameTail("й рядок\nCnfy? ", "Cnfy? "));
        Assert.True(ReadBackJudge.SameTail("Cnfy? ", "й рядок\nCnfy? "));
        Assert.False(ReadBackJudge.SameTail("й рядок\nCnfy? ", "Стан, "));
        Assert.False(ReadBackJudge.SameTail("", "Стан, "));
    }

    [Fact]
    public void The_field_readings_that_were_called_mismatches()
    {
        // Chrome, second line: the reader mid-rewrite. A reading is as long as the prefix plus the
        // new text, so the whole prefix is always in it.
        Assert.True(ReadBackJudge.IsPassing("рядок\nдругий при", "\nдругий ", "ghbdsn ", "привіт "));
        // Edge: the reader frozen at the photograph for the 300 ms the rewrite took.
        Assert.True(ReadBackJudge.SameTail(", zr yf ajnj/ ", ", zr yf ajnj/ "));
    }
}
