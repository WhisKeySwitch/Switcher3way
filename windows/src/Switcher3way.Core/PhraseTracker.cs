namespace Switcher3way.Core;

/// <summary>
/// Phrase-level language memory for auto-conversion (phrase-aware ambiguity). A faithful port of the
/// macOS <c>PhraseTracker</c>.
///
/// A "phrase" is the run of evaluated words since the last hard reset (Enter/Tab/arrows/mouse click/
/// app or focus switch — the same events that reset the word buffer). Words whose uk/ru ambiguity was
/// resolved by the preference are remembered as <see cref="WordKind.Defaulted"/>; when a later word is
/// valid in exactly one language, the defaulted words of other languages are re-converted to it in a
/// single segment replacement. Precision-first: the tracker resets on anything it can't account for
/// exactly, and a phrase locked to one language never corrects toward another.
///
/// Not thread-safe by design — the Windows engine mutates it only on its single worker thread
/// (word events and resets are both marshaled there), so no locking is needed.
/// </summary>
public sealed class PhraseTracker
{
    /// <summary>Renders a word's keys through a layout id (backed by <c>NWayResolver.Render</c>).</summary>
    public delegate string? RenderFunc(IReadOnlyList<TypedKey> keys, string layoutId);

    /// <summary>Is <paramref name="text"/> a word of <paramref name="lang"/>? Injected like the
    /// renderer, so the tracker stays free of dictionaries (backed by <c>NWayResolver.IsWord</c>).</summary>
    public delegate bool WordCheck(string text, string lang);

    /// <summary>Has the user said never to convert between these two forms of a word? Backed by the
    /// app's exception list.</summary>
    public delegate bool NeverConvertCheck(string shown, string rerendered);

    private readonly RenderFunc _render;
    private readonly WordCheck? _isWord;
    private readonly NeverConvertCheck? _neverConvert;

    /// <param name="isWord">Asked before a rescued word is re-rendered. Without it a rescued word is
    /// never re-rendered: the tracker cannot know the result is a word, and must not make a
    /// non-word.</param>
    /// <param name="neverConvert">Asked before any word is re-rendered. Without it nothing is
    /// exempt.</param>
    public PhraseTracker(RenderFunc render, WordCheck? isWord = null, NeverConvertCheck? neverConvert = null)
    {
        _render = render;
        _isWord = isWord;
        _neverConvert = neverConvert;
    }

    public abstract record WordKind
    {
        private WordKind() { }
        /// <summary>Ambiguity resolved by preference/lock — retro-correctable.</summary>
        public sealed record Defaulted(string Lang) : WordKind;
        /// <summary>Valid in exactly one language — locks the phrase.</summary>
        public sealed record Locked(string Lang) : WordKind;
        /// <summary>Kept / valid as typed — reproduced verbatim in corrections. <paramref name="Guards"/>: a word real and spelled the same in the
        /// typed language and its sibling (`ноутбук`), long enough to settle a phrase, which locked the phrase before sibling pairs, names the
        /// typed language so <see cref="GuardLang"/> can still protect with it.</summary>
        public sealed record Neutral(string? Guards = null) : WordKind;
        /// <summary>Left alone because it is not a word in <paramref name="Lang"/>, the language of the
        /// layout it was typed on (a single letter counts: it is never judged alone). It never starts a
        /// correction, but one that already spans it converts it too — otherwise the words on both sides
        /// were converted and it was stranded between them in the old layout's letters.</summary>
        public sealed record Unrecognised(string Lang) : WordKind;
        /// <summary>Left alone as a typo of the language it was typed in, although it reads as a real
        /// word of <paramref name="WouldBe"/> ("привыт" on the Russian layout: Russian holds "привык"
        /// one letter away, and it is also the keys of Ukrainian "привіт"). One word cannot tell those
        /// apart; the phrase can. A correction toward <paramref name="WouldBe"/> converts it, and may
        /// start at it. A correction toward any other language reproduces it verbatim.
        /// <paramref name="SameText"/> marks the weaker case, a word spelled the same in both
        /// languages' layouts and valid only in the other ("дякую" on the Russian layout).</summary>
        public sealed record KeptAsTypo(string WouldBe, bool SameText = false) : WordKind;
        /// <summary>Converted to <paramref name="Lang"/> by the gibberish rescue: no dictionary knows
        /// the word, only its shape fits ("Ьшскщіщае" → "Microsoft"). Like <see cref="Defaulted"/>
        /// it does not lock the phrase, and a correction toward another language may take it back.
        /// Unlike it, only when the result is a word of that language. A name is a word of no
        /// dictionary in either rendering, and re-rendering it "back" produced the keyboard mash the
        /// rescue had just removed: "Microsoft Store була" came out as "Ьшскщіщае Store була".</summary>
        public sealed record Rescued(string Lang) : WordKind;
        /// <summary>Kept as a real word of <paramref name="Typed"/>, the language of the layout it was
        /// typed on, whose keys are just as real a word of its sibling <paramref name="Other"/>, with a
        /// different spelling: "мены" on the Russian layout is the keys of Ukrainian "мені". Evidence
        /// for neither language, so it does not lock the phrase. When the phrase holds a word of
        /// <paramref name="Other"/> alone and none of <paramref name="Typed"/> alone, it goes to
        /// <paramref name="Other"/> (<see cref="BuildSiblingCorrection"/>). Recorded only while
        /// <c>NWayResolver.SiblingPairsFollowThePhrase</c> holds for that direction.
        /// openspec/changes/ukrainian-on-the-russian-layout.</summary>
        public sealed record SiblingPair(string Typed, string Other) : WordKind;
    }

    /// <summary>The other language of a Ukrainian/Russian pair, null for any other language.</summary>
    public static string? SiblingOf(string lang) => lang switch { "uk" => "ru", "ru" => "uk", _ => null };

    /// <summary>
    /// Whether the phrase holds one-language evidence for <paramref name="lang"/> and none for its
    /// sibling: a word locked to <paramref name="lang"/> (converted to it, or kept as a word of it
    /// alone), and no word locked to the sibling. <paramref name="currentLocks"/> counts the word
    /// about to be recorded as locked to <paramref name="lang"/>.
    /// </summary>
    public bool SiblingEvidenceFor(string lang, bool currentLocks = false)
    {
        if (SiblingOf(lang) is not string other) return false;
        var locks = _words.Select(w => w.Kind).OfType<WordKind.Locked>().Select(l => l.Lang).ToList();
        return !locks.Contains(other) && (currentLocks || locks.Contains(lang));
    }

    /// <summary>
    /// Whether a word kept as a typo is revisited when the phrase settles in the language it would
    /// have converted to. A switch so the measurement can print both columns
    /// (<c>KeptTypoRevisitTests</c>); rerun it before changing this.
    /// </summary>
    public static bool RevisitsKeptTypos { get; set; } = true;

    /// <summary>
    /// A second word is about to be kept although it reads as <paramref name="lang"/>. True when an
    /// earlier word of this phrase was kept the same way and reads as the same language, and nothing
    /// has locked the phrase elsewhere. One such word is a fumble more often than not. Two in one
    /// phrase agreeing on the same other language is the wrong layout; the measured odds of two by
    /// chance are printed by <c>A_word_kept_as_a_typo_is_revisited_when_the_phrase_settles</c>. The
    /// same reasoning as the run of short held words.
    ///
    /// At least one of the two must differ on screen from its other reading. Two same-text words
    /// are not accepted: a Ukrainian typo is a real Russian word about once in a hundred, and that
    /// pair was not measured.
    /// </summary>
    public bool AgreesWithAKeptTypo(string lang, bool sameText)
    {
        if (!RevisitsKeptTypos) return false;
        if (LockedLang is string locked && locked != lang) return false;
        return _words.Any(w => w.Kind is WordKind.KeptAsTypo k && k.WouldBe == lang && !(k.SameText && sameText));
    }

    public sealed class PhraseWord
    {
        public required IReadOnlyList<TypedKey> Keys { get; init; }
        public required string ShownText { get; set; } // what this word looks like on screen right now
        public required int SpacesAfter { get; set; }
        public required WordKind Kind { get; set; }
        /// <summary>For a word held as too short to decide: the languages it read as when it was
        /// held. Null for every other word, and cleared once the word is converted. The kind alone
        /// (<see cref="WordKind.Defaulted"/> to the typed language) does not say whether "the keys
        /// of бути" or "the keys of the" is waiting.</summary>
        public IReadOnlyCollection<string>? HeldReads { get; init; }
    }

    /// <summary>Maximum characters a correction may erase — bounds worst-case erase chains.</summary>
    public const int MaxCorrectionLength = 200;

    private readonly List<PhraseWord> _words = new();
    public IReadOnlyList<PhraseWord> Words => _words;

    /// <summary>Bumped on every reset; a stale generation drops a record/confirm that lost a race.</summary>
    public int Generation { get; private set; }

    /// <summary>The language the phrase is locked to (first exactly-one-language word), null if none.</summary>
    public string? LockedLang =>
        _words.Select(w => w.Kind).OfType<WordKind.Locked>().Select(l => l.Lang).FirstOrDefault();

    /// <summary>
    /// Constraint the gate required (ukrainian-on-the-russian-layout, 3.5): a word that locked the phrase
    /// before the sibling-pair rule (a sibling pair, or a shared word long enough to settle it) still
    /// protects it. On: without it, both damage counts moved in both directions.
    /// </summary>
    public static bool SiblingPairsStillProtect { get; set; } = true;

    /// <summary>
    /// The language a new word is judged against (the resolver's phraseLang). <see cref="LockedLang"/>,
    /// unless <see cref="SiblingPairsStillProtect"/> is on: then the first word that locks, is a sibling
    /// pair, or is shared by both siblings, read as the language it was typed in, as it was before sibling pairs stopped locking. Only the
    /// judgement of the next word uses it; corrections and the ambiguity default still read LockedLang.
    /// </summary>
    public string? GuardLang =>
        !SiblingPairsStillProtect ? LockedLang
        : _words.Select(w => w.Kind switch
            {
                WordKind.Locked l => l.Lang,
                WordKind.SiblingPair p => p.Typed,
                WordKind.Neutral { Guards: string g } => g,
                _ => null,
            }).FirstOrDefault(l => l is not null);

    public void Reset()
    {
        _words.Clear();
        Generation++;
    }

    /// <summary>Records an evaluated word. Pass <paramref name="ifGeneration"/> from a deferred caller
    /// so a record that lost the race against a reset is dropped instead of corrupting the phrase.</summary>
    public void Record(IReadOnlyList<TypedKey> keys, string shownText, int spacesAfter,
                       WordKind kind, int? ifGeneration = null,
                       IReadOnlyCollection<string>? heldReads = null)
    {
        if (ifGeneration is int g && g != Generation) return;
        _words.Add(new PhraseWord { Keys = keys, ShownText = shownText, SpacesAfter = spacesAfter, Kind = kind,
                                    HeldReads = heldReads });
    }

    /// <summary>
    /// Whether a word converted on the ambiguity preference takes the held words before it that read
    /// as the same language. A switch so the measurement can print both columns
    /// (<c>Held_words_follow_an_ambiguous_conversion</c>); rerun it before changing this.
    /// </summary>
    public static bool CarriesHeldWordsWithAmbiguous { get; set; } = true;

    /// <summary>
    /// The correction that goes with a word converted to <paramref name="lang"/> on the ambiguity
    /// preference or the lock: "бути з тобою" typed on the English layout used to come out as
    /// ",enb p тобою" (field log, 11 December 2026), because only a single-winner word went back
    /// for the words before it.
    ///
    /// Narrower than <see cref="BuildCorrection"/>, since a preference is weaker than a winner. Only
    /// held words are converted, and only those that read as <paramref name="lang"/>; a held word
    /// that reads as something else is a barrier, and nothing before it is touched. Unrecognised
    /// words inside the span follow. Words an earlier preference already converted are left as they
    /// are: preference against preference is no evidence. Nothing is locked by this.
    /// </summary>
    public Correction? BuildHeldCorrection(string lang, string layoutId)
    {
        if (!CarriesHeldWordsWithAmbiguous) return null;
        if (LockedLang is string locked && locked != lang) return null;

        var plan = new string?[_words.Count];
        var first = -1;
        for (var i = 0; i < _words.Count; i++)
        {
            var w = _words[i];
            if (w.HeldReads is { } reads && !reads.Contains(lang))
            {
                Array.Clear(plan, 0, i + 1);
                first = -1;
                continue;
            }
            var starts = w.HeldReads is not null;
            var joins = first >= 0 && w.Kind is WordKind.Unrecognised u && u.Lang != lang;
            if (!starts && !joins) continue;

            var rerendered = _render(w.Keys, layoutId);
            if (rerendered is null) return null;
            var shown = SoftGates.KeepingRepair(rerendered, w.ShownText);
            if (_neverConvert?.Invoke(w.ShownText, shown) == true) continue;
            if (shown == w.ShownText) continue;
            plan[i] = shown;
            if (first < 0) first = i;
        }
        first = TakeLoneLetters(plan, first, lang, layoutId, out var lone);
        return Assemble(plan, first, lang, lone);
    }

    /// <summary>
    /// Whether a lone letter typed straight before a converting word follows it. A switch so the
    /// measurement can print both columns (<c>Lone_letters_follow_the_word_after_them</c>); rerun
    /// it before changing this.
    /// </summary>
    public static bool CarriesLoneLetters { get; set; } = true;

    /// <summary>
    /// "я з тобою" typed on the English layout came out as "z p тобою" (17 December 2026). A single
    /// letter is never judged alone and is filed as unrecognised, and an unrecognised word joins a
    /// correction that already spans it but never starts one; here nothing before the letters
    /// started one.
    ///
    /// So the span is extended backwards over lone letters, from where it starts, or from the word
    /// being converted when there is no span. Each letter must be touching the span (the first
    /// word that is anything else ends the walk), must become a one-letter word of
    /// <paramref name="lang"/>, and must not be a one-letter word where it was typed: "a" and "I"
    /// before an English word typed on a Cyrillic layout stay. The letters convert nothing on
    /// their own. They follow a conversion that is happening anyway, so they add no conversions,
    /// only letters to one. Without a word check nothing is taken.
    /// </summary>
    private int TakeLoneLetters(string?[] plan, int first, string lang, string layoutId, out int taken)
    {
        taken = 0;
        if (!CarriesLoneLetters || _isWord is null) return first;
        for (var i = (first >= 0 ? first : _words.Count) - 1; i >= 0; i--)
        {
            var w = _words[i];
            if (w.Kind is not WordKind.Unrecognised u || u.Lang == lang) break;
            if (SoftGates.LetterCore(w.ShownText).Length != 1) break;
            if (_isWord(w.ShownText, u.Lang)) break;
            var rerendered = _render(w.Keys, layoutId);
            if (rerendered is null) break;
            var shown = SoftGates.KeepingRepair(rerendered, w.ShownText);
            if (shown == w.ShownText || !_isWord(shown, lang)) break;
            if (_neverConvert?.Invoke(w.ShownText, shown) == true) break;
            plan[i] = shown;
            first = i;
            taken++;
        }
        return first;
    }

    /// <summary>
    /// Whether lone letters follow a conversion when the phrase is already locked to another
    /// language. A switch so the measurement can print both columns
    /// (<c>Lone_letters_follow_a_conversion_across_a_lock</c>); rerun it before changing this.
    /// </summary>
    public static bool LoneLettersCrossALock { get; set; } = true;

    /// <summary>
    /// The lone letters straight before the word being converted to <paramref name="lang"/>, when
    /// the phrase is locked to another language: "test z p nj,j." came out as "test z p тобою"
    /// (17 December 2026, the Mac app). <see cref="BuildCorrection"/> and
    /// <see cref="BuildHeldCorrection"/> both return nothing against a lock, and the lone-letter
    /// step sat after that return, so an English word anywhere earlier in the phrase stopped it.
    ///
    /// The lock still stops everything it stopped before: held words and defaulted words are not
    /// touched, because a conversion is weaker evidence than the lock about words the lock was
    /// there for. A lone letter is different. It is no word where it was typed, it is a word of
    /// <paramref name="lang"/>, and it touches the word being converted, so it belongs to that
    /// word's layout mistake and not to the earlier part of the phrase. Same walk and same
    /// conditions as without a lock.
    ///
    /// Null unless the phrase is locked to another language; the two builders above already take
    /// lone letters otherwise. Only for a word that is being converted anyway: the held-run
    /// settlement must not call this, or letters alone would move the layout.
    /// </summary>
    public Correction? BuildLoneLetterCorrection(string lang, string layoutId)
    {
        if (!LoneLettersCrossALock) return null;
        if (LockedLang is not string locked || locked == lang) return null;
        var plan = new string?[_words.Count];
        var first = TakeLoneLetters(plan, -1, lang, layoutId, out var lone);
        return Assemble(plan, first, lang, lone);
    }

    /// <summary>An extra space arrived after the last word (no new word between) — keeps the segment
    /// character math exact for multi-space runs.</summary>
    public void NoteExtraSpace()
    {
        if (_words.Count > 0) _words[^1].SpacesAfter++;
    }

    /// <summary>A planned retro-correction: the on-screen segment to erase, its replacement, the index
    /// it starts at, and the updated word records to store once the replacement succeeded.</summary>
    public sealed record Correction(string OldSegment, string NewSegment, int FirstIndex,
                                    IReadOnlyList<PhraseWord> CorrectedWords)
    {
        /// <summary>How many lone letters the span was extended over (<see cref="CarriesLoneLetters"/>).</summary>
        public int LoneLetters { get; init; }
    }

    /// <summary>
    /// Builds the correction toward <paramref name="lang"/> (rendered through <paramref name="layoutId"/>):
    /// the segment from the first word defaulted to a *different* language through the last recorded
    /// word, or from the first word kept as a typo that reads as <paramref name="lang"/>. Defaulted
    /// words, those kept-as-typo words, and unrecognised words inside the segment, re-render their
    /// keystrokes; neutral/locked words are reproduced verbatim.
    ///
    /// Two kinds of word are reproduced verbatim although they would otherwise be re-rendered: a
    /// rescued word whose re-rendering is not a word of <paramref name="lang"/>, and a word the
    /// user's exception list names. The segment starts at the first word that really changes, so a
    /// phrase holding only such words has no correction.
    ///
    /// Null when nothing is to be re-rendered, the phrase is locked to a conflicting language, a
    /// re-render fails, or the segment exceeds the length cap.
    /// </summary>
    public Correction? BuildCorrection(string lang, string layoutId, bool currentLocks = false)
    {
        if (LockedLang is string locked && locked != lang) return null;
        // Sibling pairs join a correction toward their other language only when the phrase reads as
        // that language alone (currentLocks: the word being converted is the evidence).
        var siblings = SiblingEvidenceFor(lang, currentLocks);

        // What each word becomes: its re-rendering, or null to reproduce it as shown.
        var plan = new string?[_words.Count];
        var first = -1;
        for (var i = 0; i < _words.Count; i++)
        {
            var w = _words[i];
            var starts = w.Kind is WordKind.Defaulted d && d.Lang != lang
                         || w.Kind is WordKind.Rescued r && r.Lang != lang
                         || RevisitsKeptTypos && w.Kind is WordKind.KeptAsTypo k && k.WouldBe == lang
                         || siblings && w.Kind is WordKind.SiblingPair sp && sp.Other == lang;
            // An unrecognised word never starts a correction; one that already spans it converts it.
            var joins = first >= 0 && w.Kind is WordKind.Unrecognised u && u.Lang != lang;
            if (!starts && !joins) continue;

            var rerendered = _render(w.Keys, layoutId);
            if (rerendered is null)
            {
                if (first >= 0 || starts) return null;
                continue;
            }
            var shown = SoftGates.KeepingRepair(rerendered, w.ShownText);
            if (w.Kind is WordKind.Rescued && !(_isWord?.Invoke(shown, lang) ?? false)) continue;
            if (_neverConvert?.Invoke(w.ShownText, shown) == true) continue;
            plan[i] = shown;
            if (first < 0) first = i;
        }
        first = TakeLoneLetters(plan, first, lang, layoutId, out var lone);
        return Assemble(plan, first, lang, lone);
    }

    /// <summary>
    /// The correction a kept word can start: every <see cref="WordKind.SiblingPair"/> that reads as
    /// <paramref name="lang"/>, re-rendered through <paramref name="layoutId"/>, from the first of them
    /// through the last recorded word. Only those words change; everything else in the segment is
    /// reproduced as shown. Null unless the phrase holds evidence for <paramref name="lang"/> and none
    /// for its sibling (<see cref="SiblingEvidenceFor"/>), or when nothing changes, a re-render fails,
    /// or the segment exceeds the length cap. It does not look at <see cref="LockedLang"/>: a phrase
    /// opened by an English word says nothing about which of the two siblings it continues in.
    /// </summary>
    public Correction? BuildSiblingCorrection(string lang, string layoutId)
    {
        if (!SiblingEvidenceFor(lang)) return null;
        var plan = new string?[_words.Count];
        var first = -1;
        for (var i = 0; i < _words.Count; i++)
        {
            if (_words[i].Kind is not WordKind.SiblingPair sp || sp.Other != lang) continue;
            var rerendered = _render(_words[i].Keys, layoutId);
            if (rerendered is null) return null;
            var shown = SoftGates.KeepingRepair(rerendered, _words[i].ShownText);
            if (_neverConvert?.Invoke(_words[i].ShownText, shown) == true) continue;
            plan[i] = shown;
            if (first < 0) first = i;
        }
        return Assemble(plan, first, lang);
    }

    private Correction? Assemble(string?[] plan, int first, string lang, int loneLetters = 0)
    {
        if (first < 0) return null;

        var old = ""; var neo = "";
        var corrected = new List<PhraseWord>();
        for (var index = first; index < _words.Count; index++)
        {
            var w = _words[index];
            var spaces = new string(' ', w.SpacesAfter);
            old += w.ShownText + spaces;

            var shown = plan[index] ?? w.ShownText;
            var kind = plan[index] is null ? w.Kind : new WordKind.Defaulted(lang);
            neo += shown + spaces;
            corrected.Add(new PhraseWord { Keys = w.Keys, ShownText = shown, SpacesAfter = w.SpacesAfter, Kind = kind,
                                           HeldReads = plan[index] is null ? w.HeldReads : null });
        }
        if (old.Length > MaxCorrectionLength) return null;
        return new Correction(old, neo, first, corrected) { LoneLetters = loneLetters };
    }

    /// <summary>Commits a successful correction to the memory (with the generation captured when the
    /// correction was planned).</summary>
    public void Confirm(Correction correction, int ifGeneration)
    {
        if (ifGeneration != Generation) return;
        if (correction.FirstIndex + correction.CorrectedWords.Count != _words.Count)
        {
            Reset(); // the phrase changed shape while the retype ran — memory is unreliable
            return;
        }
        _words.RemoveRange(correction.FirstIndex, _words.Count - correction.FirstIndex);
        _words.AddRange(correction.CorrectedWords);
    }
}
