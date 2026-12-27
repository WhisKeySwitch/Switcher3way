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

    // A word whose Enter is held back (convert-a-word-sent-with-enter) is rewritten alone: the
    // Enter is not in the text, so neither the old text nor the new one ends in a boundary, and
    // the reading the rewrite wants is the prefix and the new word with nothing after it.
    [Theory]
    [InlineData("ok, ")]                 // erased, nothing typed yet
    [InlineData("ok, ghb")]              // the old word half erased
    [InlineData("ok, при")]              // the new word half typed
    [InlineData("ok, приві")]            // all but the last letter: no boundary stands in for the end
    public void With_no_boundary_a_moment_of_the_rewrite_is_passing(string landed) =>
        Assert.True(ReadBackJudge.IsPassing(landed, "ok, ", "ghbdsn", "привіт"));

    [Theory]
    [InlineData("ok, привіт")]           // the finished rewrite, which the comparison accepts
    [InlineData("ok, ghbdsn")]           // untouched: "unchanged", asked separately
    [InlineData("ok, ghbdsnпривіт")]     // the new word beside the old
    [InlineData("ok, привіт\n")]         // the Enter got into the text before the reading: not ours to pass
    public void With_no_boundary_a_wrong_result_is_not_passing(string landed) =>
        Assert.False(ReadBackJudge.IsPassing(landed, "ok, ", "ghbdsn", "привіт"));

    [Fact]
    public void With_no_boundary_and_no_text_before_the_word()
    {
        // The whole message is the word: an empty chat box. The prefix is empty.
        Assert.True(ReadBackJudge.IsPassing("ghb", "", "ghbdsn", "привіт"));
        Assert.True(ReadBackJudge.IsPassing("при", "", "ghbdsn", "привіт"));
        Assert.False(ReadBackJudge.IsPassing("привіт", "", "ghbdsn", "привіт"));
        Assert.True(ReadBackJudge.SameTail("ghbdsn", "ghbdsn"));
        Assert.False(ReadBackJudge.SameTail("ghbdsn", "привіт"));
    }

    // What Word did to typed text, read from a blank document in December 2026: the first letter
    // of a sentence, a day's name and a lone "i" capitalised, a straight apostrophe made typographic.
    [Theory]
    [InlineData("привіт ", "привіт ")]                       // as typed
    [InlineData("Привіт ", "привіт ")]                       // the first word of a sentence
    [InlineData("Ghbdsn ", "ghbdsn ")]                       // the same, on the word the user typed
    [InlineData("Test one. Привіт ", "привіт ")]             // text before it is not compared
    [InlineData("тест Monday ", "monday ")]                  // a day's name, mid-sentence
    [InlineData("Я з тобою ", "я з тобою ")]                 // a phrase correction that begins a sentence
    [InlineData("one. Привіт це ", "one. привіт це ")]       // a sentence starting inside the segment
    [InlineData("it was I who ", "i who ")]                  // a lone letter
    [InlineData("комп\u2019ютер ", "комп'ютер ")]            // the apostrophe
    [InlineData("Don\u2019t ", "don't ")]                    // both
    [InlineData("\u2018nj ", "'nj ")]                        // an opening one, as Word makes it at a word's start
    [InlineData("Привіт", "привіт")]                         // no boundary
    public void Text_the_application_changed_stands_for_what_was_typed(string screen, string typed)
    {
        Assert.Equal(screen[^typed.Length..], ReadBackJudge.TailAsTyped(screen, typed));
        Assert.EndsWith(typed, ReadBackJudge.AsTyped(screen, typed));
        Assert.Equal(screen.Length, ReadBackJudge.AsTyped(screen, typed).Length);
    }

    [Theory]
    [InlineData("прИвіт ", "привіт ")]                       // a capital inside the word
    [InlineData("ВІтаю ", "Вітаю ")]                         // the two-capitals correction that did not land
    [InlineData("Вітаю ", "ВІтаю ")]                         // and the other way round
    [InlineData("привіт ", "Привіт ")]                       // a typed capital read as lowercase
    [InlineData("привит ", "привіт ")]                       // a different letter
    [InlineData("Ривіт ", "привіт ")]                        // a different letter that happens to be a capital
    [InlineData("привіт", "привіт ")]                        // the boundary missing
    [InlineData("віт ", "привіт ")]                          // the screen shorter than what was typed
    [InlineData("don'T ", "don't ")]                         // the letter after an apostrophe is not a word start
    [InlineData("don\u2019T ", "don't ")]
    [InlineData("don't ", "don\u2019t ")]                    // a typographic apostrophe is never typed
    [InlineData("don\"t ", "don't ")]                        // another quote
    [InlineData("1St ", "1st ")]                             // nor is the letter after a digit
    [InlineData("ghbdsn привіт ", "Ghbdsn привіт ")]
    public void Any_other_difference_is_still_a_difference(string screen, string typed)
    {
        Assert.Null(ReadBackJudge.TailAsTyped(screen, typed));
        Assert.Equal(screen, ReadBackJudge.AsTyped(screen, typed));
    }

    [Fact]
    public void Nothing_typed_stands_for_nothing()
    {
        Assert.Equal("", ReadBackJudge.TailAsTyped("привіт ", ""));
        Assert.Equal("привіт ", ReadBackJudge.AsTyped("привіт ", ""));
    }
}
