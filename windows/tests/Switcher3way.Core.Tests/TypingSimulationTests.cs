using System.Text;
using Switcher3way.Core;
using Switcher3way.Dictionaries;
using Xunit;
using Xunit.Abstractions;

namespace Switcher3way.Core.Tests;

/// <summary>
/// Scores the resolver the way the user experiences it: whole paragraphs typed through it word after
/// word, with the layout moving as the app moves it and the phrase memory carrying across words.
///
/// Per-word tests cannot settle the question this fixes. A short word is deliberately left undecided
/// so a later word can settle it, and "later" only exists in a sequence. Judged one word at a time
/// that policy looks like a catastrophic loss of recall; judged over a paragraph it costs nothing.
/// Both scenarios below therefore run as sequences, against the real dictionaries:
///
///   RECOVERY  — you started typing with the wrong layout active. Is the text right when you stop?
///               This is what the app is for, and the precision fix must not cost it anything.
///   DAMAGE    — you are typing in your own language and fumbling keys at a realistic rate. How many
///               words does the app mangle, and how often does it drag the layout away? This is the
///               number that made a user leave: "crap in english layout here and there".
/// </summary>
// Shares a collection with every class that reads or flips PhraseTracker's static measurement
// switches: xUnit runs classes in parallel, and a measurement that turns a rule off for a moment
// otherwise fails whichever tracker test happens to run during it.
[Collection("PhraseTracker switches")]
public class TypingSimulationTests
{
    private readonly ITestOutputHelper _out;
    public TypingSimulationTests(ITestOutputHelper o) => _out = o;

    private static readonly HunspellDictionaryValidator Real = new();

    private const string Keys = "qwertyuiop[]asdfghjkl;'zxcvbnm,.";
    private const string Uk = "йцукенгшщзхїфівапролджєячсмитьбю";
    private const string Ru = "йцукенгшщзхъфывапролджэячсмитьбю";

    private static Dictionary<char, char> Reverse(string layout)
    {
        var m = new Dictionary<char, char>();
        for (int i = 0; i < Keys.Length; i++) m[layout[i]] = Keys[i];
        return m;
    }
    private static readonly Dictionary<char, char> UkToKey = Reverse(Uk);
    private static readonly Dictionary<char, char> RuToKey = Reverse(Ru);

    private static List<TypedKey>? KeysFor(string word) => KeysFor(word, UkToKey);

    private static List<TypedKey>? KeysFor(string word, Dictionary<char, char> map)
    {
        var keys = new List<TypedKey>();
        foreach (var ch in word)
        {
            char k;
            if (map.TryGetValue(ch, out var mapped)) k = mapped;
            else if (Keys.Contains(ch)) k = ch;
            else return null;
            keys.Add(new TypedKey(k, Shift: false, Caps: false));
        }
        return keys;
    }

    /// <summary>A catalog whose current layout moves, because in a real session the app moves it.</summary>
    private sealed class MovingCatalog : ILayoutCatalog
    {
        private readonly string[] _ids;
        public string Current;
        public MovingCatalog(string current, params string[] ids) { Current = current; _ids = ids; }
        public IReadOnlyList<Layout> InstalledLayouts() => _ids.Select(i => new Layout(i, i)).ToList();
        public string? CurrentLayoutId() => Current;
        public string? Render(IReadOnlyList<TypedKey> keys, Layout layout)
        {
            var sb = new StringBuilder();
            foreach (var k in keys)
            {
                int i = Keys.IndexOf((char)k.KeyCode);
                if (i < 0) return null;
                sb.Append(layout.Id switch { "uk" => Uk[i], "ru" => Ru[i], _ => Keys[i] });
            }
            return sb.ToString();
        }
    }

    private sealed class NoAlways : IAlwaysConvertList { public bool IsAlwaysConvert(string w) => false; }

    /// <summary>
    /// One typing session, driving the real <see cref="NWayResolver"/> and <see cref="PhraseTracker"/>
    /// and reacting to their outcomes as <c>Engine.AutoConvert</c> does — minus the rewriting, which
    /// is the platform's business and not what is under test here.
    /// </summary>
    private sealed class Session
    {
        private readonly MovingCatalog _cat;
        private readonly NWayResolver _r;
        private readonly PhraseTracker _phrase;
        private readonly string _preferred;
        // Mirrors Engine's held-run state: a run of short words all reading as the same language
        // settles the phrase between them, which is the only thing that can rescue a message whose
        // every word is too short to decide on its own.
        private string? _heldLang;
        private int _heldRun;
        private string? _settledLang;
        private const int HeldRunSettles = 2;
        public readonly List<string> Screen = new();
        public int LayoutSwitches;
        /// <summary>Short words left undecided for a later word to settle — the policy's whole bet.</summary>
        public int Deferred;
        /// <summary>Words a later word came back and converted — the bet paying off.</summary>
        public int RetroFixed;

        private readonly Dictionary<char, char> _map;

        // Resolve an ambiguous word as Engine does (the lock decides only when it is a candidate,
        // otherwise the preference). The older measurements keep the simpler rule they were taken
        // with, under which a uk/ru word after an English lock is never converted at all.
        private readonly bool _ambiguityAsEngine;

        public Session(string startLayout, string[] installed, string preferred = "uk",
                       Dictionary<char, char>? map = null, bool ambiguityAsEngine = false)
        {
            _ambiguityAsEngine = ambiguityAsEngine;
            _map = map ?? UkToKey;
            _cat = new MovingCatalog(startLayout, installed);
            _r = new NWayResolver(_cat, Real, new NoAlways());
            // With the word check, as Engine builds it: the lone-letter rule asks it.
            _phrase = new PhraseTracker((keys, layoutId) => _r.Render(keys, layoutId), _r.IsWord);
            _preferred = preferred;
        }

        /// <summary>The writer changes the layout themselves; not a switch the app made.</summary>
        public void SwitchByHand(string layoutId) => _cat.Current = layoutId;
        public string CurrentLayout => _cat.Current;

        private void SwitchTo(string layoutId)
        {
            if (_cat.Current != layoutId) { _cat.Current = layoutId; LayoutSwitches++; }
        }

        private void Apply(IReadOnlyList<TypedKey> keys, string converted, string layoutId,
                           PhraseTracker.WordKind kind, int gen)
        {
            Screen.Add(converted);
            SwitchTo(layoutId);
            _phrase.Record(keys, converted, 1, kind, gen);
        }

        private void Keep(IReadOnlyList<TypedKey> keys, string shown, PhraseTracker.WordKind kind, int gen,
                          IReadOnlyCollection<string>? heldReads = null)
        {
            Screen.Add(shown);
            _phrase.Record(keys, shown, 1, kind, gen, heldReads);
        }

        /// <summary>Held words that came along with an ambiguous conversion.</summary>
        public int Carried;
        /// <summary>Lone letters a correction was extended over.</summary>
        public int LoneLetters;

        /// <summary>Re-render the earlier deferred words into the settled language, as the engine does.</summary>
        private void Retro(string lang, string layoutId, bool heldOnly = false, bool forAWord = false,
                           bool currentLocks = false)
        {
            var corr = heldOnly ? _phrase.BuildHeldCorrection(lang, layoutId)
                                : _phrase.BuildCorrection(lang, layoutId, currentLocks);
            // As Engine: only for a word that is being converted, never for a held-run settlement.
            if (forAWord) corr ??= _phrase.BuildLoneLetterCorrection(lang, layoutId);
            if (corr is null) return;
            LoneLetters += corr.LoneLetters;
            // A span made only of lone letters is not the held-word rule firing.
            if (heldOnly && corr.CorrectedWords.Count > corr.LoneLetters) Carried++;
            for (int i = 0; i < corr.CorrectedWords.Count; i++)
            {
                if (Screen[corr.FirstIndex + i] != corr.CorrectedWords[i].ShownText) RetroFixed++;
                Screen[corr.FirstIndex + i] = corr.CorrectedWords[i].ShownText;
            }
            _phrase.Confirm(corr, _phrase.Generation);
        }

        /// <summary>Sibling-pair corrections made after a kept word, as the engine makes them.</summary>
        public int SiblingFixes;

        /// <summary>After a kept word: the sibling pairs of the phrase go to the language it now reads as
        /// alone, and the layout follows (openspec/changes/ukrainian-on-the-russian-layout).</summary>
        private void FollowSiblings()
        {
            foreach (var lang in new[] { "uk", "ru" })
            {
                if (_r.SiblingLayoutOf(lang) is not Layout layout) continue;
                var corr = _phrase.BuildSiblingCorrection(lang, layout.Id);
                if (corr is null) continue;
                for (int i = 0; i < corr.CorrectedWords.Count; i++)
                {
                    if (Screen[corr.FirstIndex + i] != corr.CorrectedWords[i].ShownText) RetroFixed++;
                    Screen[corr.FirstIndex + i] = corr.CorrectedWords[i].ShownText;
                }
                _phrase.Confirm(corr, _phrase.Generation);
                SwitchTo(layout.Id);
                SiblingFixes++;
                return;
            }
        }

        public void Type(string word)
        {
            var keys = KeysFor(word, _map);
            if (keys is null) { Screen.Add(word); return; }
            int gen = _phrase.Generation;
            var shown = _r.RenderCurrent(keys) ?? word;
            var currentLang = _cat.Current!;

            switch (_r.Evaluate(keys, capsLock: false, phraseLang: _phrase.GuardLang ?? _settledLang))
            {
                case Outcome.Keep k:
                    _heldLang = null; _heldRun = 0; _settledLang = null;
                    if (k.WouldBe is Winner agreed && _phrase.AgreesWithAKeptTypo(agreed.Lang, k.SameText))
                    {
                        Retro(agreed.Lang, agreed.LayoutId, currentLocks: true);
                        Apply(keys, agreed.Converted, agreed.LayoutId,
                              new PhraseTracker.WordKind.Locked(agreed.Lang), gen);
                        break;
                    }
                    Keep(keys, shown, _r.KeptKind(keys, k, shown, currentLang), gen);
                    FollowSiblings();
                    break;

                case Outcome.Defer defer:
                {
                    Deferred++;
                    Keep(keys, shown, new PhraseTracker.WordKind.Defaulted(currentLang), gen,
                         defer.Winners.Select(x => x.Lang).ToArray());
                    var only = defer.Winners.Count == 1 ? defer.Winners[0] : null;
                    if (only is null || only.Lang != _heldLang)
                    { _heldLang = only?.Lang; _heldRun = only is null ? 0 : 1; }
                    else _heldRun++;
                    if (_heldRun >= HeldRunSettles && only is not null)
                    {
                        Retro(only.Lang, only.LayoutId);
                        SwitchTo(only.LayoutId);
                        _settledLang = only.Lang;
                        _heldLang = null; _heldRun = 0;
                    }
                    break;
                }

                case Outcome.Convert conv:
                {
                    _heldLang = null; _heldRun = 0; _settledLang = null;
                    var d = conv.Decision;
                    Retro(d.TargetLayoutId, d.TargetLayoutId, forAWord: true, currentLocks: true);
                    Apply(keys, d.Converted, d.TargetLayoutId,
                          new PhraseTracker.WordKind.Locked(d.TargetLayoutId), gen);
                    break;
                }

                case Outcome.Ambiguous amb:
                {
                    _heldLang = null; _heldRun = 0; _settledLang = null;
                    var t = _phrase.LockedLang ?? _preferred;
                    var w = _ambiguityAsEngine
                        ? NWayResolver.ResolveAmbiguity(amb.Winners, _phrase.LockedLang, _preferred)?.Winner
                        : amb.Winners.FirstOrDefault(x => x.Lang == t);
                    if (w is null) { Keep(keys, amb.Original, new PhraseTracker.WordKind.Neutral(), gen); break; }
                    Retro(w.Lang, w.LayoutId, heldOnly: true, forAWord: true);
                    Apply(keys, w.Converted, w.LayoutId, new PhraseTracker.WordKind.Defaulted(w.Lang), gen);
                    break;
                }
            }
        }
    }

    // ------------------------------------------------------------------ scenarios

    private static string[] WordsOf(string corpus) =>
        corpus.Split(new[] { ' ', '\n', '\r', '\t', ',', '.', '!', '?', ';', ':' },
                     StringSplitOptions.RemoveEmptyEntries)
              .Select(w => w.Trim().ToLowerInvariant())
              .Where(w => w.Length >= 2)
              .ToArray();

    /// <summary>Deterministic fumbles at a fixed rate, so a regression shows up as a changed number
    /// rather than as noise.</summary>
    private static string[] WithTypos(string[] words, int oneIn)
    {
        var res = (string[])words.Clone();
        uint seed = 20260821;
        for (int i = 0; i < words.Length; i++)
        {
            seed = seed * 1664525 + 1013904223;
            if (seed % (uint)oneIn != 0 || words[i].Length < 3) continue;
            int at = (int)(seed >> 16) % (words[i].Length - 1);
            res[i] = ((seed >> 8) % 3) switch
            {
                0 => words[i].Remove(at, 1),
                1 => words[i].Insert(at, words[i][at].ToString()),
                _ => Transpose(words[i], at),
            };
        }
        return res;
    }

    private static string Transpose(string w, int at)
    {
        var a = w.ToCharArray();
        (a[at], a[at + 1]) = (a[at + 1], a[at]);
        return new string(a);
    }

    private static bool IsCyrillic(string s) => s.Any(c => (c >= 'а' && c <= 'я') || c is 'і' or 'ї' or 'є');

    /// <summary>
    /// Every way of deciding "leave it alone" reports itself distinctly. This matters more than it
    /// looks: doing nothing is the app's most common decision and changes nothing on screen, so the
    /// log is the only evidence that the guard ran at all — and the reasons are only worth logging if
    /// they are actually right.
    /// </summary>
    [Fact]
    public void Every_reason_for_leaving_a_word_alone_is_reported()
    {
        var cat = new MovingCatalog("uk", "en", "uk");
        var r = new NWayResolver(cat, Real, new NoAlways());
        Outcome Eval(string typed, string? phrase = null) =>
            r.Evaluate(KeysFor(typed)!, capsLock: false, phraseLang: phrase);

        // A real Ukrainian word, typed in the Ukrainian layout.
        Assert.Equal(KeepReason.ValidInCurrent, Assert.IsType<Outcome.Keep>(Eval("програма")).Reason);

        // A typo that renders as a real English word, six letters or more: the near-miss test finds the
        // Ukrainian word one key away and stops it. This is the guard doing the job it was added for.
        // (It used to be shown on "рукую"/"here.", but at five letters the guard is no longer consulted
        // — at that length nearly every string has a real neighbour, and it refused 16 wrong-layout
        // words for every 0 typos in a field log — so the example is found among longer typos.)
        var corpusWords = PrecisionRecallCorpus.Uk.Split((char[]?)null, StringSplitOptions.RemoveEmptyEntries)
            .Select(w => w.Trim(',', '.', '!', '?', ':', ';').ToLowerInvariant()).Where(w => w.Length >= 7).Distinct();
        var longTypos = corpusWords
            .SelectMany(w => Enumerable.Range(0, w.Length).Select(i => w.Remove(i, 1))
                             .Concat(Enumerable.Range(0, w.Length - 1).Select(i => w[..i] + w[i + 1] + w[i] + w[(i + 2)..])))
            .Where(t => t.Length >= 6 && KeysFor(t) is not null);
        var caught = longTypos.Where(t => Eval(t) is Outcome.Keep { Reason: KeepReason.LooksLikeATypo }).ToList();
        _out.WriteLine($"typo guard examples (6+ letters): {string.Join(", ", caught)}");
        Assert.NotEmpty(caught);
        // At five letters the hit stands: "рукую" → "here." converts.
        Assert.IsType<Outcome.Convert>(Eval("рукую"));

        // A fumble that is not a word anywhere. No conversion was ever on the table, so the near-miss
        // test is never paid — the reason is the cheaper one, and it says so.
        Assert.Equal(KeepReason.NotAWordAnywhere, Assert.IsType<Outcome.Keep>(Eval("програмаа")).Reason);

        // "цу" reads as "we" in English, but the phrase is established Ukrainian and two letters is
        // not enough to overturn that.
        Assert.Equal(KeepReason.PhraseDisagrees, Assert.IsType<Outcome.Keep>(Eval("цу", phrase: "uk")).Reason);

        // Four and five letters against the phrase. "hello" typed on the Ukrainian layout after a
        // Ukrainian word is "руддщ": letter mash, not a fumbled Ukrainian word, so it converts. It
        // used to be refused outright. "рукую" in the same position is word-shaped Ukrainian and one
        // edit from a real word, so there the phrase still wins.
        Assert.Equal("hello", Assert.IsType<Outcome.Convert>(Eval("руддщ", phrase: "uk")).Decision.Converted);
        Assert.Equal(KeepReason.PhraseDisagrees, Assert.IsType<Outcome.Keep>(Eval("рукую", phrase: "uk")).Reason);

        // The same word with nothing to go on is held, not kept — a different outcome entirely.
        Assert.IsType<Outcome.Defer>(Eval("цу"));
    }

    /// <summary>
    /// The bet the policy makes, on its own: a phrase that opens with short words. Those are left
    /// alone at the time — nothing yet distinguishes a two-letter Ukrainian word from a two-letter
    /// English one — and the first word long enough to settle the language comes back and converts
    /// them. If this does not hold, deferring short words is simply lost recall.
    /// </summary>
    [Fact]
    public void A_phrase_that_opens_short_is_repaired_by_the_word_that_settles_it()
    {
        // "як ти пишеш" typed with the English layout still active: zr, nb, gbitim.
        var s = new Session("en", new[] { "en", "uk" });
        foreach (var w in new[] { "як", "ти", "пишеш" }) s.Type(w);

        Assert.Equal(2, s.Deferred);                             // the two short words waited
        Assert.Equal(new[] { "як", "ти", "пишеш" }, s.Screen);   // and were fixed once "пишеш" landed
        Assert.True(s.RetroFixed >= 2, $"retro-fixed only {s.RetroFixed}");
    }

    /// <summary>
    /// A short message where no single word is long enough to settle anything — "як ти?" is two
    /// two-letter words. Each is held on arrival, because at that length a dictionary hit means
    /// nothing; but two in a row reading as the same language is evidence in a way that neither is
    /// alone, and that is what converts them. Without this the caution would simply break short
    /// messages, which is most of what people type into a chat box.
    /// </summary>
    [Fact]
    public void A_message_of_only_short_words_is_settled_by_the_words_agreeing()
    {
        var s = new Session("en", new[] { "en", "uk" });
        foreach (var w in new[] { "як", "ти" }) s.Type(w);

        Assert.Equal(2, s.Deferred);
        Assert.Equal(new[] { "як", "ти" }, s.Screen);
    }

    /// <summary>
    /// The December 2026 report: "привіт це нова версія" typed with the Russian layout active. The
    /// greeting lands as "привыт", and Russian holds "привык" one ordinary letter away, so on its own
    /// it is kept as a typo. "це" then settles the phrase as Ukrainian and moves the layout, and the
    /// greeting used to stay as it was. Now the correction goes back for it. ("привіт це нова
    /// версія", the sentence as first typed, is still not fixed: "нова" is a real Russian word of
    /// four letters and locks the phrase as Russian before "версія" arrives.)
    /// </summary>
    [Fact]
    public void A_greeting_kept_as_a_typo_is_fixed_when_the_next_word_settles_the_phrase()
    {
        var s = new Session("ru", new[] { "en", "uk", "ru" });
        foreach (var w in new[] { "привіт", "це", "версія" }) s.Type(w);
        Assert.Equal(new[] { "привіт", "це", "версія" }, s.Screen);
    }

    /// <summary>
    /// Two words in a row kept as typos, both reading as Ukrainian: "привыт" (beside "привык") and
    /// "выдправив" (beside "выправив"). Neither converts alone. Together they are not two fumbles.
    /// </summary>
    [Fact]
    public void Two_words_kept_as_typos_that_read_as_the_same_language_convert_together()
    {
        var s = new Session("ru", new[] { "en", "uk", "ru" });
        foreach (var w in new[] { "привіт", "я", "вже", "відправив" }) s.Type(w);
        Assert.Equal("привіт", s.Screen[0]);
        Assert.Equal("відправив", s.Screen[3]);
    }

    /// <summary>The same keys from a Russian writer: a real Russian word next, and nothing moves.</summary>
    [Fact]
    public void A_real_typo_stays_when_the_phrase_carries_on_in_its_own_language()
    {
        // "привыт" typed by a Russian writer who meant "привык", then Russian words.
        var s = new Session("ru", new[] { "en", "uk", "ru" }, map: RuToKey);
        foreach (var w in new[] { "привыт", "работать", "каждый", "день" }) s.Type(w);
        Assert.Equal(new[] { "привыт", "работать", "каждый", "день" }, s.Screen);
        Assert.Equal(0, s.LayoutSwitches);
    }

    /// <summary>
    /// The reported failure, as a paragraph rather than as a word: type Ukrainian in the Ukrainian
    /// layout, fumble one word in eight, and count what the app breaks. Every mangled word is one the
    /// user has to go back and repair by hand, and every layout switch is the rest of the sentence
    /// arriving in the wrong alphabet.
    /// </summary>
    [Theory]
    [InlineData("en", "uk")]
    [InlineData("en", "uk", "ru")]
    public void Fumbling_your_own_language_changes_nothing(params string[] installed)
    {
        foreach (var (corpus, layout) in new[] { (PrecisionRecallCorpus.Uk, "uk"), (PrecisionRecallCorpus.En, "en") })
        {
            var typed = WithTypos(WordsOf(corpus), oneIn: 8);
            var s = new Session(layout, installed);
            foreach (var w in typed) s.Type(w);

            var mangled = new List<string>();
            for (int i = 0; i < typed.Length; i++)
                if (s.Screen[i] != typed[i]) mangled.Add($"{typed[i]}->{s.Screen[i]}");

            _out.WriteLine($"{layout} in {string.Join("+", installed)}: {typed.Length} words, " +
                           $"{mangled.Count} mangled, {s.LayoutSwitches} layout switches");
            Assert.Empty(mangled);
            Assert.Equal(0, s.LayoutSwitches);
        }
    }

    /// <summary>
    /// The other side of the trade, and the reason the cure cannot simply be "convert less": start
    /// typing with the wrong layout and the whole paragraph must still come out right.
    /// </summary>
    [Theory]
    [InlineData("en", "uk")]
    [InlineData("en", "uk", "ru")]
    public void Typing_a_paragraph_in_the_wrong_layout_still_recovers(params string[] installed)
    {
        var uk = WordsOf(PrecisionRecallCorpus.Uk);
        var s = new Session("en", installed);
        foreach (var w in uk) s.Type(w);
        var leftLatin = s.Screen.Where(x => !IsCyrillic(x)).ToList();

        var en = WordsOf(PrecisionRecallCorpus.En);
        var s2 = new Session("uk", installed);
        foreach (var w in en) s2.Type(w);
        var leftCyrillic = s2.Screen.Where(IsCyrillic).ToList();

        _out.WriteLine($"{string.Join("+", installed)}: uk-in-en left {leftLatin.Count}/{uk.Length} Latin, " +
                       $"en-in-uk left {leftCyrillic.Count}/{en.Length} Cyrillic");
        Assert.Empty(leftLatin);
        Assert.Empty(leftCyrillic);
    }

    // ------------------------------------------------------------------ held words and an ambiguous word

    /// <summary>
    /// The field sentence of 11 December 2026: "бути з тобою" on the English layout came out as
    /// ",enb p тобою". The last word is valid in Ukrainian and Russian and was converted on the
    /// preference; nothing went back for the two before it.
    /// </summary>
    [Fact]
    public void Held_words_before_an_ambiguous_word_are_converted_with_it()
    {
        var s = new Session("en", new[] { "en", "uk", "ru" });
        foreach (var w in new[] { "бути", "з", "тобою" }) s.Type(w);
        Assert.Equal(new[] { "бути", "з", "тобою" }, s.Screen);
    }

    /// <summary>
    /// Held words following an ambiguous conversion
    /// (openspec/changes/carry-held-words-with-an-ambiguous-conversion), printed with the rule off
    /// and on. RECOVERY and DAMAGE as in the kept-typo measurement below, with one difference: the
    /// damage run fumbles every word of the phrase's first word of three letters or more, not only
    /// six and up, because the words this rule touches are the short ones.
    ///
    /// That wider damage run reads 30 phrases changed of 87,843 (uk 8, ru 14, en 8), with this rule
    /// off or on: four- and five-letter fumbles typed before anything settles the phrase, which
    /// are words on another layout ("пшиу" → "gibe", "ifne" → "шату", "міта" → "мыта"). It is
    /// printed and compared across the switch, not asserted at 30, so that fixing it is not a test
    /// failure. One fix was measured and dropped on 11 December 2026: holding such a word when it
    /// looks like a fumble of the typed language gave 14 (winner in another script) or 1 (any
    /// winner), and made 29 of 89 English words typed alone on the Ukrainian layout wait. See
    /// <see cref="Words_typed_alone"/> and openspec/changes/short-words-that-open-a-phrase.
    /// </summary>
    [Fact]
    public void Held_words_follow_an_ambiguous_conversion()
    {
        const int Window = 6;
        var installed = new[] { "en", "uk", "ru" };
        var texts = new[]
        {
            (Lang: "uk", Words: WordsOf(PrecisionRecallCorpus.Uk), Map: UkToKey),
            (Lang: "ru", Words: WordsOf(PrecisionRecallCorpus.Ru), Map: RuToKey),
            (Lang: "en", Words: WordsOf(PrecisionRecallCorpus.En), Map: UkToKey),
        };
        var was = PhraseTracker.CarriesHeldWordsWithAmbiguous;
        var damagedWhenOn = 0; var damagedWhenOff = 0;
        try
        {
            foreach (var on in new[] { false, true })
            {
                PhraseTracker.CarriesHeldWordsWithAmbiguous = on;
                var label = on ? "on " : "off";

                foreach (var t in texts)
                    foreach (var wrong in installed.Where(l => l != t.Lang))
                    {
                        int phrases = 0, exact = 0, wrongWords = 0, words = 0, carried = 0;
                        for (int i = 0; i + Window <= t.Words.Length; i++)
                        {
                            var meant = t.Words.Skip(i).Take(Window).ToArray();
                            if (meant.Any(w => KeysFor(w, t.Map) is null)) continue;
                            var s = new Session(wrong, installed, map: t.Map);
                            foreach (var w in meant) s.Type(w);
                            phrases++; words += Window; carried += s.Carried;
                            int bad = Enumerable.Range(0, Window).Count(j => s.Screen[j] != meant[j]);
                            wrongWords += bad;
                            if (bad == 0) exact++;
                        }
                        _out.WriteLine($"CARRY {label} RECOVERY {t.Lang} typed on {wrong}: {exact}/{phrases} phrases exact, "
                                       + $"{wrongWords}/{words} words wrong, rule fired {carried} times");
                    }

                foreach (var t in texts)
                {
                    int phrases = 0, damaged = 0, switches = 0, carried = 0;
                    var examples = new List<string>();
                    for (int i = 0; i + Window <= t.Words.Length; i++)
                        for (int at = 0; at < Window; at++)
                        {
                            var window = t.Words.Skip(i).Take(Window).ToArray();
                            if (window[at].Length < 3) continue;
                            foreach (var fumble in FumblesOf(window[at]).Distinct())
                            {
                                var typed = (string[])window.Clone();
                                typed[at] = fumble;
                                if (typed.Any(w => KeysFor(w, t.Map) is null)) continue;
                                var s = new Session(t.Lang, installed, map: t.Map);
                                foreach (var w in typed) s.Type(w);
                                phrases++; carried += s.Carried;
                                switches += s.LayoutSwitches;
                                if (!s.Screen.SequenceEqual(typed))
                                {
                                    damaged++;
                                    if (examples.Count < 40) examples.Add($"[{string.Join(" ", typed)}] => [{string.Join(" ", s.Screen)}]");
                                }
                            }
                        }
                    if (on) damagedWhenOn += damaged; else damagedWhenOff += damaged;
                    _out.WriteLine($"CARRY {label} DAMAGE {t.Lang} on {t.Lang}, one fumble anywhere: {damaged}/{phrases} phrases changed, "
                                   + $"{switches} layout switches, rule fired {carried} times: {string.Join(" | ", examples)}");
                }
            }
        }
        finally { PhraseTracker.CarriesHeldWordsWithAmbiguous = was; }
        Assert.Equal(damagedWhenOff, damagedWhenOn);
    }

    // ------------------------------------------------------------------ lone letters

    /// <summary>
    /// 17 December 2026, the installed app: "я з тобою" typed on the English layout came out as
    /// "z p тобою". A single letter is never judged alone, and nothing went back for the two.
    /// </summary>
    [Fact]
    public void A_lone_letter_follows_the_word_after_it()
    {
        var installed = new[] { "en", "uk", "ru" };
        string[] Typed(string layout, params string[] words)
        {
            var s = new Session(layout, installed);
            foreach (var w in words) s.Type(w);
            return s.Screen.ToArray();
        }
        Assert.Equal(new[] { "я", "з", "тобою" }, Typed("en", "я", "з", "тобою"));   // before an ambiguous word
        Assert.Equal(new[] { "я", "хочу" }, Typed("en", "я", "хочу"));
        Assert.Equal(new[] { "я", "програміст" }, Typed("en", "я", "програміст"));  // before a single winner
        Assert.Equal(new[] { "a", "keyboard" }, Typed("uk", "a", "keyboard"));       // and the other way
        // A letter that is a word where it was typed stays: Latin "a" would be "ф".
        Assert.Equal(new[] { "a", "програміст" }, Typed("en", "a", "програміст"));
        // A letter that becomes no word stays: "x" would be "ч".
        Assert.Equal(new[] { "x", "програміст" }, Typed("en", "x", "програміст"));
        // Only letters touching the conversion: a word between them ends the walk.
        Assert.Equal(new[] { "z", "plan", "програміст" }, Typed("en", "z", "plan", "програміст"));
    }

    /// <summary>
    /// 17 December 2026, the Mac app: "test z p nj,j." came out as "test z p тобою". Both
    /// correction builders return nothing against a lock, and the lone-letter step sat after that
    /// return, so an English word earlier in the phrase stopped the letters following.
    /// </summary>
    [Fact]
    public void A_lone_letter_follows_a_conversion_across_a_lock()
    {
        var installed = new[] { "en", "uk", "ru" };
        string[] Typed(params string[] words)
        {
            var s = new Session("en", installed, ambiguityAsEngine: true);
            foreach (var w in words) s.Type(w);
            return s.Screen.ToArray();
        }
        Assert.Equal(new[] { "test", "я", "з", "тобою" }, Typed("test", "я", "з", "тобою"));      // ambiguous word
        Assert.Equal(new[] { "test", "я", "програміст" }, Typed("test", "я", "програміст"));       // single winner
        // The same refusals as without a lock.
        Assert.Equal(new[] { "test", "a", "програміст" }, Typed("test", "a", "програміст"));
        Assert.Equal(new[] { "test", "x", "програміст" }, Typed("test", "x", "програміст"));
        Assert.Equal(new[] { "test", "z", "plan", "програміст" }, Typed("test", "z", "plan", "програміст"));
        // The lock still stops what it stopped: the English word itself is never re-rendered.
        Assert.Equal("test", Typed("test", "я", "з", "тобою")[0]);

        var was = PhraseTracker.LoneLettersCrossALock;
        try
        {
            PhraseTracker.LoneLettersCrossALock = false;
            Assert.Equal(new[] { "test", "z", "p", "тобою" }, Typed("test", "я", "з", "тобою"));
        }
        finally { PhraseTracker.LoneLettersCrossALock = was; }
    }

    private static string[] WordsWithLetters(string corpus) =>
        corpus.Split(new[] { ' ', '\n', '\r', '\t', ',', '.', '!', '?', ';', ':' },
                     StringSplitOptions.RemoveEmptyEntries)
              .Select(w => w.Trim().ToLowerInvariant())
              .Where(w => w.Length >= 1)
              .ToArray();

    /// <summary>
    /// Lone letters following the word after them, printed with the rule off and on. The other
    /// measurements in this file drop one-letter words from the corpus; this one keeps them and
    /// scores only the six-word phrases that hold one.
    ///
    ///   RECOVERY: such a phrase begun in the wrong layout. Phrases exact, words left wrong.
    ///   DAMAGE:   such a phrase in the writer's own language on its own layout, with one word of
    ///             three letters or more fumbled, every fumble at every position. The rule adds
    ///             no conversions, so the count of changed phrases must not move, and the number
    ///             of times it fired there is printed.
    ///   EXPOSED:  the closed set the rule can touch, per layout pair: the keys whose letter is no
    ///             word where it is typed and a one-letter word in the other language.
    /// </summary>
    [Fact]
    public void Lone_letters_follow_the_word_after_them()
    {
        const int Window = 6;
        var installed = new[] { "en", "uk", "ru" };
        var texts = new[]
        {
            (Lang: "uk", Words: WordsWithLetters(PrecisionRecallCorpus.Uk), Map: UkToKey),
            (Lang: "ru", Words: WordsWithLetters(PrecisionRecallCorpus.Ru), Map: RuToKey),
            (Lang: "en", Words: WordsWithLetters(PrecisionRecallCorpus.En), Map: UkToKey),
        };
        var was = PhraseTracker.CarriesLoneLetters;
        var damagedWhenOn = 0; var damagedWhenOff = 0; var firedInDamage = 0;
        var exactWhenOn = 0; var exactWhenOff = 0;
        try
        {
            foreach (var on in new[] { false, true })
            {
                PhraseTracker.CarriesLoneLetters = on;
                var label = on ? "on " : "off";

                foreach (var t in texts)
                    foreach (var wrong in installed.Where(l => l != t.Lang))
                    {
                        int phrases = 0, exact = 0, wrongWords = 0, words = 0, fired = 0, lettersWrong = 0, letters = 0;
                        for (int i = 0; i + Window <= t.Words.Length; i++)
                        {
                            var meant = t.Words.Skip(i).Take(Window).ToArray();
                            if (!meant.Any(w => w.Length == 1)) continue;
                            if (meant.Any(w => KeysFor(w, t.Map) is null)) continue;
                            var s = new Session(wrong, installed, map: t.Map);
                            foreach (var w in meant) s.Type(w);
                            phrases++; words += Window; fired += s.LoneLetters;
                            int bad = Enumerable.Range(0, Window).Count(j => s.Screen[j] != meant[j]);
                            wrongWords += bad;
                            letters += meant.Count(w => w.Length == 1);
                            lettersWrong += Enumerable.Range(0, Window).Count(j => meant[j].Length == 1 && s.Screen[j] != meant[j]);
                            if (bad == 0) exact++;
                        }
                        if (on) exactWhenOn += exact; else exactWhenOff += exact;
                        _out.WriteLine($"LONE {label} RECOVERY {t.Lang} typed on {wrong}: {exact}/{phrases} phrases exact, "
                                       + $"{wrongWords}/{words} words wrong, {lettersWrong}/{letters} lone letters wrong, letters taken {fired}");
                    }

                foreach (var t in texts)
                {
                    int phrases = 0, damaged = 0, switches = 0, fired = 0;
                    var examples = new List<string>();
                    for (int i = 0; i + Window <= t.Words.Length; i++)
                    {
                        var window = t.Words.Skip(i).Take(Window).ToArray();
                        if (!window.Any(w => w.Length == 1)) continue;
                        for (int at = 0; at < Window; at++)
                        {
                            if (window[at].Length < 3) continue;
                            foreach (var fumble in FumblesOf(window[at]).Distinct())
                            {
                                var typed = (string[])window.Clone();
                                typed[at] = fumble;
                                if (typed.Any(w => KeysFor(w, t.Map) is null)) continue;
                                var s = new Session(t.Lang, installed, map: t.Map);
                                foreach (var w in typed) s.Type(w);
                                phrases++; fired += s.LoneLetters;
                                switches += s.LayoutSwitches;
                                if (!s.Screen.SequenceEqual(typed))
                                {
                                    damaged++;
                                    if (examples.Count < 12) examples.Add($"[{string.Join(" ", typed)}] => [{string.Join(" ", s.Screen)}]");
                                }
                            }
                        }
                    }
                    if (on) { damagedWhenOn += damaged; firedInDamage += fired; } else damagedWhenOff += damaged;
                    _out.WriteLine($"LONE {label} DAMAGE {t.Lang} on {t.Lang}, one fumble anywhere: {damaged}/{phrases} phrases changed, "
                                   + $"{switches} layout switches, letters taken {fired}: {string.Join(" | ", examples)}");
                }
            }
        }
        finally { PhraseTracker.CarriesLoneLetters = was; }

        var r = new NWayResolver(new MovingCatalog("en", installed), Real, new NoAlways());
        string Row(string lang) => lang switch { "uk" => Uk, "ru" => Ru, _ => Keys };
        foreach (var from in installed)
            foreach (var to in installed.Where(l => l != from))
            {
                var set = Enumerable.Range(0, Keys.Length)
                    .Where(k => char.IsLetter(Row(from)[k]) && char.IsLetter(Row(to)[k]) && Row(from)[k] != Row(to)[k]
                                && !r.IsWord(Row(from)[k].ToString(), from) && r.IsWord(Row(to)[k].ToString(), to))
                    .Select(k => $"{Row(from)[k]}→{Row(to)[k]}");
                _out.WriteLine($"LONE EXPOSED typed on {from}, converting to {to}: {string.Join(" ", set)}");
            }

        Assert.Equal(damagedWhenOff, damagedWhenOn);
        Assert.True(exactWhenOn > exactWhenOff, $"the rule recovered nothing: {exactWhenOff} -> {exactWhenOn}");
        _out.WriteLine($"LONE letters taken in all damage runs with the rule on: {firedInDamage}");
    }

    /// <summary>
    /// Lone letters following a conversion when the phrase is already locked to another language
    /// (<see cref="PhraseTracker.LoneLettersCrossALock"/>), printed with the switch off and on.
    /// Sessions resolve an ambiguous word as Engine does; the measurement above does not, and
    /// under its rule a uk/ru word after an English lock is never converted, so this path could
    /// not fire there.
    ///
    ///   RECOVERY: an English word typed correctly on the English layout, then a six-word phrase
    ///             holding a one-letter word, typed without switching. Every corpus window, after
    ///             each of a fixed set of English openers. Phrases exact, lone letters wrong.
    ///   DAMAGE:   the same damage run as the measurement above (the writer's own language on its
    ///             own layout, one fumble anywhere, windows holding a one-letter word), with the
    ///             Engine's ambiguity rule. The count of changed phrases must not move, the count
    ///             of words differing from what was typed must not rise, and each phrase where a
    ///             letter was taken across a lock is printed (TAKEN).
    ///   MIXED:    an English opener, then the writer's own language typed on its own layout with
    ///             one fumble anywhere: the phrase is locked to English while nothing is in the
    ///             wrong layout. Same two numbers.
    /// </summary>
    [Fact]
    public void Lone_letters_follow_a_conversion_across_a_lock()
    {
        const int Window = 6;
        var installed = new[] { "en", "uk", "ru" };
        var openers = new[] { "test", "hello", "today", "please", "microsoft", "update" };
        var texts = new[]
        {
            (Lang: "uk", Words: WordsWithLetters(PrecisionRecallCorpus.Uk), Map: UkToKey),
            (Lang: "ru", Words: WordsWithLetters(PrecisionRecallCorpus.Ru), Map: RuToKey),
            (Lang: "en", Words: WordsWithLetters(PrecisionRecallCorpus.En), Map: UkToKey),
        };
        var was = PhraseTracker.LoneLettersCrossALock;
        var exact = new Dictionary<bool, int>(); var damaged = new Dictionary<bool, int>();
        var wordsOff = new Dictionary<bool, int>();   // words on screen that differ from what was typed
        var firedInDamage = 0;
        try
        {
            foreach (var on in new[] { false, true })
            {
                PhraseTracker.LoneLettersCrossALock = on;
                var label = on ? "on " : "off";
                exact[on] = 0; damaged[on] = 0; wordsOff[on] = 0;

                foreach (var t in texts.Where(x => x.Lang != "en"))
                {
                    int phrases = 0, ok = 0, lettersWrong = 0, letters = 0, fired = 0, openerChanged = 0;
                    var examples = new List<string>();
                    for (int i = 0; i + Window <= t.Words.Length; i++)
                    {
                        var meant = t.Words.Skip(i).Take(Window).ToArray();
                        if (!meant.Any(w => w.Length == 1)) continue;
                        if (meant.Any(w => KeysFor(w, t.Map) is null)) continue;
                        foreach (var opener in openers)
                        {
                            var s = new Session("en", installed, preferred: t.Lang, map: t.Map, ambiguityAsEngine: true);
                            s.Type(opener);
                            foreach (var w in meant) s.Type(w);
                            phrases++; fired += s.LoneLetters;
                            if (s.Screen[0] != opener) openerChanged++;
                            int bad = Enumerable.Range(0, Window).Count(j => s.Screen[j + 1] != meant[j]);
                            letters += meant.Count(w => w.Length == 1);
                            lettersWrong += Enumerable.Range(0, Window).Count(j => meant[j].Length == 1 && s.Screen[j + 1] != meant[j]);
                            if (bad == 0 && s.Screen[0] == opener) ok++;
                            else if (on && examples.Count < 6) examples.Add($"[{string.Join(" ", s.Screen)}]");
                        }
                    }
                    exact[on] += ok;
                    _out.WriteLine($"LOCK {label} RECOVERY english opener, then {t.Lang} typed on en: {ok}/{phrases} phrases exact, "
                                   + $"{lettersWrong}/{letters} lone letters wrong, letters taken {fired}, opener changed {openerChanged}: "
                                   + string.Join(" | ", examples));
                }

                foreach (var mixed in new[] { false, true })
                    foreach (var t in texts)
                    {
                        if (mixed && t.Lang == "en") continue;
                        int phrases = 0, bad = 0, switches = 0, fired = 0;
                        var examples = new List<string>();
                        for (int i = 0; i + Window <= t.Words.Length; i++)
                        {
                            var window = t.Words.Skip(i).Take(Window).ToArray();
                            if (!window.Any(w => w.Length == 1)) continue;
                            for (int at = 0; at < Window; at++)
                            {
                                if (window[at].Length < 3) continue;
                                foreach (var fumble in FumblesOf(window[at]).Distinct())
                                {
                                    var typed = (string[])window.Clone();
                                    typed[at] = fumble;
                                    if (typed.Any(w => KeysFor(w, t.Map) is null)) continue;
                                    // Mixed: the opener is typed on the English layout and the writer
                                    // then switches by hand, as a person does.
                                    var s = new Session(mixed ? "en" : t.Lang, installed, preferred: t.Lang == "en" ? "uk" : t.Lang,
                                                        map: t.Map, ambiguityAsEngine: true);
                                    var expect = typed.ToList();
                                    if (mixed) { s.Type("test"); s.SwitchByHand(t.Lang); expect.Insert(0, "test"); }
                                    foreach (var w in typed) s.Type(w);
                                    phrases++; fired += s.LoneLetters;
                                    switches += s.LayoutSwitches;
                                    if (on && s.LoneLetters > 0)
                                        _out.WriteLine($"LOCK on  TAKEN [{string.Join(" ", expect)}] => [{string.Join(" ", s.Screen)}]");
                                    if (!s.Screen.SequenceEqual(expect))
                                    {
                                        bad++;
                                        wordsOff[on] += Enumerable.Range(0, expect.Count).Count(j => s.Screen[j] != expect[j]);
                                        if (examples.Count < 6) examples.Add($"[{string.Join(" ", expect)}] => [{string.Join(" ", s.Screen)}]");
                                    }
                                }
                            }
                        }
                        damaged[on] += bad;
                        if (on) firedInDamage += fired;
                        _out.WriteLine($"LOCK {label} {(mixed ? "MIXED english opener, then" : "DAMAGE")} {t.Lang} on {t.Lang}, one fumble anywhere: "
                                       + $"{bad}/{phrases} phrases changed, {switches} layout switches, letters taken {fired}: {string.Join(" | ", examples)}");
                    }
            }
        }
        finally { PhraseTracker.LoneLettersCrossALock = was; }

        _out.WriteLine($"LOCK letters taken in all damage and mixed runs with the switch on: {firedInDamage}; "
                       + $"words differing from what was typed, off {wordsOff[false]}, on {wordsOff[true]}");
        Assert.Equal(damaged[false], damaged[true]);
        // A letter taken in a damage run is one the app's own earlier mistake displaced: an English
        // writer's fumble was converted, the layout went with it, and "i" came out as "ш". Taking
        // it back with the next converted word can only bring the screen closer to what was typed.
        Assert.True(wordsOff[true] <= wordsOff[false],
                    $"the switch moved words away from what was typed: {wordsOff[false]} -> {wordsOff[true]}");
        Assert.True(exact[true] > exact[false], $"the switch recovered nothing: {exact[false]} -> {exact[true]}");
    }

    // ------------------------------------------------------------------ kept typos, revisited

    private static IEnumerable<string> FumblesOf(string w)
    {
        for (int i = 0; i < w.Length; i++) yield return w.Remove(i, 1);
        for (int i = 0; i < w.Length; i++) yield return w.Insert(i, w[i].ToString());
        for (int i = 0; i + 1 < w.Length; i++) if (w[i] != w[i + 1]) yield return Transpose(w, i);
    }

    /// <summary>
    /// A word kept as a typo, revisited once the phrase settles in the language it reads as
    /// (openspec/changes/revisit-words-kept-as-typos). Printed with the rule off and on.
    ///
    ///   RECOVERY: a phrase begun in the wrong layout, from every position in the corpus, six words
    ///             long. How many phrases end up exactly as meant, and how many words are left wrong.
    ///   DAMAGE:   a phrase in the writer's own language on its own layout that opens with a fumbled
    ///             word, followed by the five words that follow it in the corpus. Every fumble of
    ///             every word of six letters or more. Anything on screen that differs from what was
    ///             typed, and any layout switch, is damage.
    ///   EXPOSED:  of those fumbles, how many are kept as a typo while reading as a word of another
    ///             language. These are the only words the rule can ever touch.
    /// </summary>
    [Fact]
    public void A_word_kept_as_a_typo_is_revisited_when_the_phrase_settles()
    {
        const int Window = 6;
        var installed = new[] { "en", "uk", "ru" };
        var texts = new[]
        {
            (Lang: "uk", Words: WordsOf(PrecisionRecallCorpus.Uk), Map: UkToKey),
            (Lang: "ru", Words: WordsOf(PrecisionRecallCorpus.Ru), Map: RuToKey),
            (Lang: "en", Words: WordsOf(PrecisionRecallCorpus.En), Map: UkToKey),
        };
        var was = PhraseTracker.RevisitsKeptTypos;
        try
        {
            foreach (var on in new[] { false, true })
            {
                PhraseTracker.RevisitsKeptTypos = on;
                var label = on ? "on " : "off";

                foreach (var t in texts)
                    foreach (var wrong in installed.Where(l => l != t.Lang))
                    {
                        int phrases = 0, exact = 0, wrongWords = 0, words = 0;
                        for (int i = 0; i + Window <= t.Words.Length; i++)
                        {
                            var meant = t.Words.Skip(i).Take(Window).ToArray();
                            if (meant.Any(w => KeysFor(w, t.Map) is null)) continue;
                            var s = new Session(wrong, installed, map: t.Map);
                            foreach (var w in meant) s.Type(w);
                            phrases++; words += Window;
                            int bad = Enumerable.Range(0, Window).Count(j => s.Screen[j] != meant[j]);
                            wrongWords += bad;
                            if (bad == 0) exact++;
                        }
                        _out.WriteLine($"REVISIT {label} RECOVERY {t.Lang} typed on {wrong}: {exact}/{phrases} phrases exact, "
                                       + $"{wrongWords}/{words} words wrong");
                    }

                foreach (var t in texts)
                {
                    int phrases = 0, damaged = 0, switches = 0, exposed = 0;
                    var examples = new List<string>();
                    for (int i = 0; i + Window <= t.Words.Length; i++)
                    {
                        if (t.Words[i].Length < 6) continue;
                        var rest = t.Words.Skip(i + 1).Take(Window - 1).ToArray();
                        foreach (var fumble in FumblesOf(t.Words[i]).Distinct())
                        {
                            if (fumble.Length < 6) continue;
                            var typed = new[] { fumble }.Concat(rest).ToArray();
                            if (typed.Any(w => KeysFor(w, t.Map) is null)) continue;
                            var s = new Session(t.Lang, installed, map: t.Map);
                            foreach (var w in typed) s.Type(w);
                            phrases++;
                            switches += s.LayoutSwitches;
                            if (!s.Screen.SequenceEqual(typed))
                            {
                                damaged++;
                                if (examples.Count < 12) examples.Add($"[{string.Join(" ", typed)}] => [{string.Join(" ", s.Screen)}]");
                            }
                        }
                    }
                    _out.WriteLine($"REVISIT {label} DAMAGE {t.Lang} on {t.Lang}, fumble first: {damaged}/{phrases} phrases changed, "
                                   + $"{switches} layout switches: {string.Join(" | ", examples)}");
                }
            }

            // What the rules can touch at all: fumbles of the writer's own words, on the writer's own
            // layout, that are kept while reading as a word of another language. Two such words in one
            // phrase, reading as the same language, are what the agreement rule would convert wrongly.
            foreach (var t in texts)
            {
                var r = new NWayResolver(new MovingCatalog(t.Lang, installed), Real, new NoAlways());
                int total = 0;
                var typo = new List<string>(); var same = new List<string>();
                foreach (var w in t.Words.Distinct().Where(w => w.Length >= 4))
                    foreach (var fumble in FumblesOf(w).Distinct())
                    {
                        var keys = KeysFor(fumble, t.Map);
                        if (keys is null) continue;
                        total++;
                        if (r.Evaluate(keys, false, null) is Outcome.Keep { WouldBe: Winner wb } k)
                            (k.SameText ? same : typo).Add($"{fumble}~{wb.Converted}[{wb.Lang}]");
                    }
                double p1 = (double)typo.Count / total, p2 = (double)same.Count / total;
                _out.WriteLine($"REVISIT EXPOSED {t.Lang} on {t.Lang}: of {total} fumbles, {typo.Count} kept as a typo and {same.Count} kept as same-text "
                               + $"while reading as another language; two agreeing by chance about 1 in {1 / Math.Max(p1 * p1 + 2 * p1 * p2, 1e-12):N0} pairs: "
                               + $"{string.Join(" ", typo.Take(8))} / {string.Join(" ", same.Take(8))}");
            }
        }
        finally { PhraseTracker.RevisitsKeptTypos = was; }
    }


    // ------------------------------------------------------------------ sibling pairs

    /// <summary>
    /// openspec/changes/ukrainian-on-the-russian-layout, section 1: the baseline, before the rule
    /// exists. A sibling pair is a word real in both Russian and Ukrainian whose readings on the two
    /// layouts differ only at the keys they place differently (мены/мені, сіном/сыном). Today such a
    /// word, typed on the wrong sibling layout, is kept and locks the phrase to the language it was
    /// typed in.
    ///
    ///   FIELD  — the two field cases of 25 December 2026 and the spec's mirror examples.
    ///   REACH  — of each corpus's words typed on the sibling layout, how many are sibling pairs,
    ///            and how many are spelled the same and real only in the meant language.
    ///   FIX    — six-word phrases of one language typed on the other's layout: exact phrases.
    ///   RISK   — six-word phrases typed on their own layout with one word of the sibling language
    ///            inserted (spelled the same on both layouts, real only there): phrases changed.
    /// Printed, not asserted: these are the figures the rule is gated against.
    /// </summary>
    [Fact]
    public void Sibling_pairs_baseline()
    {
        const int Window = 6;
        var installed = new[] { "en", "uk", "ru" };

        var mode = "off";
        void Field(string label, string start, Dictionary<char, char> map, params string[] meant)
        {
            var s = new Session(start, installed, map: map, ambiguityAsEngine: true);
            foreach (var w in meant) s.Type(w);
            _out.WriteLine($"SIBLING {mode} FIELD {label}: typed on {start} [{string.Join(" ", meant)}] => "
                           + $"[{string.Join(" ", s.Screen)}], {s.LayoutSwitches} layout switch(es), {s.SiblingFixes} sibling fix(es)");
        }
        foreach (var w in new[] { "так", "обламала", "обломала", "та", "да", "мені", "мены", "прогулянку",
                                  "лісом", "лысом", "очень", "горжусь", "сыном", "сіном", "пахло" })
            _out.WriteLine($"SIBLING WORD {w}: uk={Real.IsValidWord(w, "uk")} ru={Real.IsValidWord(w, "ru")}");

        var texts = new[]
        {
            (Lang: "uk", Sib: "ru", Words: WordsOf(PrecisionRecallCorpus.Uk), Map: UkToKey),
            (Lang: "ru", Sib: "uk", Words: WordsOf(PrecisionRecallCorpus.Ru), Map: RuToKey),
        };
        var cat = new MovingCatalog("uk", installed);
        string? On(string word, Dictionary<char, char> map, string layout)
        {
            var k = KeysFor(word, map);
            return k is null ? null : cat.Render(k, new Layout(layout, layout));
        }

        foreach (var t in texts)
        {
            int words = 0, pairs = 0, sameOnlyMeant = 0, sameBoth = 0;
            var ex = new List<string>();
            foreach (var w in t.Words.Distinct())
            {
                var shown = On(w, t.Map, t.Sib);
                if (shown is null) continue;
                words++;
                bool vMeant = Real.IsValidWord(w, t.Lang), vShown = Real.IsValidWord(shown, t.Sib);
                if (shown != w && vMeant && vShown) { pairs++; if (ex.Count < 15) ex.Add($"{shown}/{w}"); }
                else if (shown == w && vMeant && !Real.IsValidWord(w, t.Sib)) sameOnlyMeant++;
                else if (shown == w && vMeant) sameBoth++;
            }
            _out.WriteLine($"SIBLING REACH {t.Lang} typed on {t.Sib}: of {words} distinct words, {pairs} sibling pairs, "
                           + $"{sameOnlyMeant} spelled the same and real only in {t.Lang}, {sameBoth} the same and real in both: "
                           + string.Join(" ", ex));
        }

        var was = (NWayResolver.SiblingPairsUkOnRu, NWayResolver.SiblingPairsRuOnUk);
        try
        {
            foreach (var (m, ukOnRu, ruOnUk) in new[] { ("off", false, false), ("uk-on-ru", true, false),
                                                       ("ru-on-uk", false, true), ("both", true, true) })
            {
                mode = m;
                NWayResolver.SiblingPairsUkOnRu = ukOnRu; NWayResolver.SiblingPairsRuOnUk = ruOnUk;
                Field("uk on ru", "ru", UkToKey, "так", "обламала", "мені", "прогулянку", "лісом");
                Field("mixed on ru", "ru", UkToKey, "та", "да", "обломала", "мені", "прогулянку", "лісом");
                Field("ru on uk", "uk", RuToKey, "очень", "горжусь", "сыном");
                Field("ru on uk, pair first", "uk", RuToKey, "сыном", "очень", "горжусь");
                Field("uk on uk", "uk", UkToKey, "пахло", "сіном");
                foreach (var t in texts)
                {
                    bool IsPair(string w)
                    {
                        var shown = On(w, t.Map, t.Sib);
                        return shown is not null && shown != w && Real.IsValidWord(w, t.Lang) && Real.IsValidWord(shown, t.Sib);
                    }
                    int phrases = 0, exact = 0, wrongWords = 0, switches = 0, failedWithPair = 0, wrongPairs = 0;
                    for (int i = 0; i + Window <= t.Words.Length; i++)
                    {
                        var meant = t.Words.Skip(i).Take(Window).ToArray();
                        if (meant.Any(w => KeysFor(w, t.Map) is null)) continue;
                        var s = new Session(t.Sib, installed, map: t.Map, ambiguityAsEngine: true);
                        foreach (var w in meant) s.Type(w);
                        phrases++; switches += s.LayoutSwitches;
                        int bad = Enumerable.Range(0, Window).Count(j => s.Screen[j] != meant[j]);
                        wrongWords += bad;
                        wrongPairs += Enumerable.Range(0, Window).Count(j => s.Screen[j] != meant[j] && IsPair(meant[j]));
                        if (bad == 0) exact++;
                        else if (meant.Any(IsPair)) failedWithPair++;
                    }
                    _out.WriteLine($"SIBLING {mode} FIX {t.Lang} typed on {t.Sib}: {exact}/{phrases} phrases exact, "
                                   + $"{wrongWords}/{phrases * Window} words wrong, {switches} layout switches; "
                                   + $"{failedWithPair} of the failed phrases hold a sibling pair, {wrongPairs} wrong words are sibling pairs");
                }

                foreach (var t in texts)
                {
                    // The other corpus's words that a writer of t.Lang could drop in unchanged: real only in
                    // the sibling language, spelled the same on both layouts, four letters and up.
                    var other = texts.First(x => x.Lang == t.Sib);
                    var inserts = other.Words.Distinct()
                        .Where(w => w.Length >= 4 && On(w, other.Map, t.Lang) == w
                                    && Real.IsValidWord(w, t.Sib) && !Real.IsValidWord(w, t.Lang))
                        .ToArray();
                    int phrases = 0, changed = 0, switches = 0;
                    var ex = new List<string>();
                    for (int i = 0; i + Window <= t.Words.Length; i++)
                    {
                        var window = t.Words.Skip(i).Take(Window).ToList();
                        window.Insert(i % (Window + 1), inserts[i % inserts.Length]);
                        if (window.Any(w => KeysFor(w, t.Map) is null && KeysFor(w, other.Map) is null)) continue;
                        var s = new Session(t.Lang, installed, map: t.Map, ambiguityAsEngine: true);
                        foreach (var w in window)
                        {
                            // The inserted word is typed with the same keys on either layout.
                            if (KeysFor(w, t.Map) is null) s.Type(On(w, other.Map, t.Lang)!); else s.Type(w);
                        }
                        phrases++; switches += s.LayoutSwitches;
                        if (!s.Screen.SequenceEqual(window))
                        {
                            changed++;
                            if (ex.Count < 8) ex.Add($"[{string.Join(" ", window)}] => [{string.Join(" ", s.Screen)}]");
                        }
                    }
                    _out.WriteLine($"SIBLING {mode} RISK {t.Lang} on {t.Lang} with one {t.Sib}-only word inserted "
                                   + $"({inserts.Length} candidates): {changed}/{phrases} phrases changed, {switches} layout switches: "
                                   + string.Join(" | ", ex));
                }

            }
        }
        finally { (NWayResolver.SiblingPairsUkOnRu, NWayResolver.SiblingPairsRuOnUk) = was; }
    }


    /// <summary>The spec's scenarios, end to end on Hunspell, with both directions and both constraints on.</summary>
    [Fact]
    public void Sibling_pairs_field_cases()
    {
        var installed = new[] { "en", "uk", "ru" };
        var was = (NWayResolver.SiblingPairsUkOnRu, NWayResolver.SiblingPairsRuOnUk,
                   NWayResolver.SiblingEvidenceSkipsNearMiss, PhraseTracker.SiblingPairsStillProtect);
        try
        {
            NWayResolver.SiblingPairsUkOnRu = true; NWayResolver.SiblingPairsRuOnUk = true;
            NWayResolver.SiblingEvidenceSkipsNearMiss = true; PhraseTracker.SiblingPairsStillProtect = true;
            (string[] Screen, string Layout) Run(string start, Dictionary<char, char> map, params string[] meant)
            {
                var s = new Session(start, installed, map: map, ambiguityAsEngine: true);
                foreach (var w in meant) s.Type(w);
                return (s.Screen.ToArray(), s.CurrentLayout);
            }
            var a = Run("ru", UkToKey, "так", "обламала", "мені", "прогулянку", "лісом");
            Assert.Equal(new[] { "так", "обламала", "мені", "прогулянку", "лісом" }, a.Screen);
            Assert.Equal("uk", a.Layout);
            var b = Run("ru", UkToKey, "та", "да", "обломала", "мені", "прогулянку", "лісом");
            Assert.Equal(new[] { "та", "да", "обломала", "мены", "прогулянку", "лысом" }, b.Screen);
            Assert.Equal("ru", b.Layout);
            var c = Run("uk", RuToKey, "сегодня", "горжусь", "сыном");
            Assert.Equal(new[] { "сегодня", "горжусь", "сыном" }, c.Screen);
            Assert.Equal("ru", c.Layout);
            var d = Run("uk", RuToKey, "сыном", "сегодня", "горжусь");
            Assert.Equal(new[] { "сыном", "сегодня", "горжусь" }, d.Screen);
            Assert.Equal("ru", d.Layout);
            var e = Run("uk", UkToKey, "пахло", "сіном");
            Assert.Equal(new[] { "пахло", "сіном" }, e.Screen);
            Assert.Equal("uk", e.Layout);
            // A writer's own typo that is a real word of the sibling is no evidence (near-miss).
            var f = Run("ru", RuToKey, "мого", "думаю", "о", "том", "как", "быстро");
            Assert.Equal(new[] { "мого", "думаю", "о", "том", "как", "быстро" }, f.Screen);
            Assert.Equal("ru", f.Layout);
            var h = Run("uk", UkToKey, "дивился", "старі", "фільми");
            Assert.Equal(new[] { "дивился", "старі", "фільми" }, h.Screen);
            Assert.Equal("uk", h.Layout);
            // A word that settled the phrase before the rule still protects it.
            var g = Run("ru", RuToKey, "мой", "ноутбук", "уже", "стрый");
            Assert.Equal(new[] { "мой", "ноутбук", "уже", "стрый" }, g.Screen);
            Assert.Equal("ru", g.Layout);
            var i = Run("uk", UkToKey, "на", "околиці", "міта");
            Assert.Equal(new[] { "на", "околиці", "міта" }, i.Screen);
            Assert.Equal("uk", i.Layout);
        }
        finally
        {
            (NWayResolver.SiblingPairsUkOnRu, NWayResolver.SiblingPairsRuOnUk,
             NWayResolver.SiblingEvidenceSkipsNearMiss, PhraseTracker.SiblingPairsStillProtect) = was;
        }
    }


    // ------------------------------------------------------------------ words typed alone

    /// <summary>
    /// A word typed alone on the wrong layout: the whole message, or the first word of one. Every
    /// distinct corpus word of four and five letters, on each wrong layout, with nothing before it.
    /// "Acts at once" means converted at its own space; "held" means it waits for a second word,
    /// which for a one-word message is the trigger.
    ///
    /// This is a gate because a rule that protects against fumbles can pass every other measurement
    /// in this file and still fail here. One did, on 11 December 2026: holding a four- or five-letter
    /// word that looks like a fumble of the typed language cut the damaged phrases below from 30 to
    /// 14, and held 29 of the 89 English words here on the Ukrainian layout ("that", "this", "when",
    /// "have"). It was dropped. The Ukrainian/Russian pairs are printed and not asserted: there a
    /// word is usually spelled with the sibling's letters and kept, which is a different subject.
    /// </summary>
    [Fact]
    public void Words_typed_alone()
    {
        var installed = new[] { "en", "uk", "ru" };
        var texts = new[]
        {
            (Lang: "uk", Words: WordsOf(PrecisionRecallCorpus.Uk), Map: UkToKey),
            (Lang: "ru", Words: WordsOf(PrecisionRecallCorpus.Ru), Map: RuToKey),
            (Lang: "en", Words: WordsOf(PrecisionRecallCorpus.En), Map: UkToKey),
        };
        var was = NWayResolver.LengthByWinner;
        var waiting = new List<string>();
        try
        {
            foreach (var on in new[] { false, true })
            {
                NWayResolver.LengthByWinner = on;
                foreach (var t in texts)
                    foreach (var wrong in installed.Where(l => l != t.Lang))
                    {
                        int n = 0, acts = 0, kept = 0; var held = new List<string>();
                        foreach (var w in t.Words.Distinct().Where(w => w.Length is 4 or 5))
                        {
                            var keys = KeysFor(w, t.Map);
                            if (keys is null) continue;
                            var r = new NWayResolver(new MovingCatalog(wrong, installed), Real, new NoAlways());
                            n++;
                            switch (r.Evaluate(keys, false, null))
                            {
                                case Outcome.Convert or Outcome.Ambiguous or Outcome.Rescued: acts++; break;
                                case Outcome.Defer: held.Add($"{w}({r.RenderCurrent(keys)})"); break;
                                default: kept++; break;
                            }
                        }
                        _out.WriteLine($"ALONE {(on ? "by winner" : "shorter  ")} {t.Lang} typed on {wrong}: {acts}/{n} act at once, "
                                       + $"{held.Count} held, {kept} kept: {string.Join(" ", held)}");
                        bool crossScript = (t.Lang == "en") != (wrong == "en");
                        if (on && crossScript) waiting.AddRange(held.Select(h => $"{h} on {wrong}"));
                    }
            }
        }
        finally { NWayResolver.LengthByWinner = was; }
        Assert.Empty(waiting);
    }

}
