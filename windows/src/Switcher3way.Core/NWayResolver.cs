namespace Switcher3way.Core;

/// <summary>
/// N-way layout detection: renders the typed keys through every installed layout that has a
/// dictionary, validates the word in that layout's language, and switches only when there is
/// exactly one unambiguous target. Precision-first — words valid in more than one language
/// (e.g. <c>там</c> in uk &amp; ru) are left alone. A faithful port of the macOS <c>NWayResolver</c>.
/// </summary>
public sealed class NWayResolver
{
    private readonly ILayoutCatalog _layouts;
    private readonly IDictionaryValidator _dict;
    private readonly IAlwaysConvertList _always;

    public NWayResolver(ILayoutCatalog layouts, IDictionaryValidator dict, IAlwaysConvertList always)
    {
        _layouts = layouts;
        _dict = dict;
        _always = always;
    }

    /// <summary>
    /// The length at which a dictionary hit becomes evidence on its own.
    ///
    /// Below it, two independent things go wrong at once. The hit itself means little: 160 of the 676
    /// two-letter Latin strings are in the English dictionary — <c>ft</c>, <c>bf</c>, <c>kw</c>,
    /// <c>lb</c> — so a short Ukrainian typo has roughly a one-in-four chance of "being an English
    /// word". And the obvious cross-check, asking whether the typed text is a near miss of a word in
    /// the language being typed, stops working too: a word has about (alphabet × 2 × length) one-edit
    /// neighbours, so short words have a near miss almost by definition. Measured against genuine
    /// wrong-layout typing, <see cref="TypoGuard.NearMiss"/> cries wolf on 100% of two-letter words,
    /// 30–40% of four-letter ones, and 0% from six characters up, in both directions.
    ///
    /// So very short words are not decided here at all — they are handed to the phrase around them —
    /// and the near-miss cross-check is only consulted where it still discriminates.
    /// </summary>
    public const int UndecidableBelow = 4;

    /// <summary>
    /// Whether a word's length is the letter count of the word it would become (true), or the
    /// shorter of that and the letters as typed (the rule before December 2026). A switch so the
    /// measurement can print both columns (<c>TypingSimulationTests.Words_typed_alone</c>); rerun it
    /// before changing this. Counting every typed symbol instead, punctuation included, gave the same
    /// gain for lone words and converted 4 of 1,399 Ukrainian typos where this converts 1.
    /// </summary>
    public static bool LengthByWinner { get; set; } = true;

    /// <summary>
    /// The length from which <see cref="TypoGuard.NearMiss"/> is worth listening to. See
    /// <see cref="UndecidableBelow"/> for why it is useless below this, and note the band between the
    /// two: four and five characters, where the dictionary hit is worth something but the cross-check
    /// is not, so the hit is acted on unless the phrase says otherwise.
    /// </summary>
    public const int NearMissTrustedFrom = 6;

    /// <summary>
    /// The gibberish rescue acts only from this length up. A rescue candidate carries even less
    /// evidence than a short dictionary hit (no dictionary vouches for it at all), but the words
    /// that motivated the feature — <c>апка</c>, <c>айді</c>, <c>Лншм</c> — are four letters, and
    /// below four the shape signals stop meaning anything: almost any 2–3-letter cluster is a
    /// legitimate abbreviation in one of the languages (<c>хз</c>, <c>пн</c>, <c>msg</c>,
    /// <c>pwd</c>). Measured in <c>RescueQualityTests</c> against the checked-in fixture.
    /// </summary>
    public const int RescueFloor = 4;

    /// <summary>
    /// Whether a lone held word may settle on the strength of having no vowel in the language it was
    /// typed in (<c>щт</c> for "on"). <b>ON for Windows since 0.7.0.</b>
    ///
    /// It was admitted on a fixture of 76 legitimate vowel-less abbreviations reading 0 converted,
    /// and that number was not the evidence it looked like: the fixture did not hold <c>шт</c>, and
    /// in one user's two days of logs the rule fired 27 times, 22 of them turning "2 шт" into
    /// "2 in" with the layout (0.8.0). The fixture's tokens are now a production table,
    /// <see cref="VowelLessAbbreviations"/>, which the predicate below consults, so "0 of 76" is true
    /// by construction and proves nothing. The evidence is <c>VowelLessEnumerationTests</c>: the
    /// strings this rule can convert are a closed set (117 per Cyrillic layout, each a listed English
    /// short word's keys), and every one is classified there as an abbreviation or as noise. A new
    /// string fails that test until someone decides which it is.
    ///
    /// <b>This deliberately diverges from macOS, which keeps it off.</b> The change that introduced
    /// the rule set the bar at zero *on both* ports, and `NSSpellChecker` measured 2/76 on the old
    /// fixture (<c>см</c> reading as <c>cv</c>). The divergence is accepted rather than overlooked: the rule is
    /// identical on both sides and only the dictionary behind it differs, so holding Windows at a
    /// precision cost it does not have would be punishing Windows users for a macOS dictionary
    /// weakness. The ports already differ in what they can validate — Bulgarian exists only here —
    /// and this constant is per-platform by construction for that reason. Switching macOS on needs
    /// the same enumeration run against its own dictionary first.
    /// </summary>
    public const bool VowelLessHeldWordEnabled = true;

    /// <summary>
    /// The vowel-less held-word rule as a predicate: a held word reading as exactly one language,
    /// whose rendering differs from what was typed (a same-text sibling-language hit is not evidence
    /// of noise), which has no vowel of the typed language, and which is not a known vowel-less
    /// abbreviation of it (<see cref="VowelLessAbbreviations"/>: <c>шт</c>, <c>кг</c>, <c>пн</c>).
    /// <paramref name="enabled"/> defaults to the switch above; tests pass true to exercise the
    /// predicate itself.
    /// </summary>
    public static bool HeldWordSettlesAlone(string original, IReadOnlyList<Winner> winners, string typedLang,
                                            string typedVowels, bool enabled = VowelLessHeldWordEnabled)
    {
        if (!enabled || winners.Count != 1) return false;
        var core = SoftGates.LetterCore(original).ToLowerInvariant();
        if (SoftGates.LetterCore(winners[0].Converted).ToLowerInvariant() == core) return false;
        if (VowelLessAbbreviations.Contains(core, typedLang)) return false;
        return !WordShape.HasVowel(core, typedVowels);
    }

    /// <summary>
    /// Does a word valid in the language being typed carry enough letters to settle what language
    /// the phrase is in? From <see cref="UndecidableBelow"/> up, yes. Below it, no: the dictionaries
    /// accept single letters and two-letter abbreviations (e, z, wt, ye), and in a field log those
    /// locked the phrase to English 35 times and then had four- and five-letter Ukrainian words
    /// refused as "disagreeing" with it.
    /// </summary>
    public static bool SettlesPhrase(string shownText) =>
        SoftGates.LetterCore(shownText).Length >= UndecidableBelow;

    /// <summary>
    /// Ukrainian typed on the Russian layout: a kept word real in both languages with different
    /// spellings ("мены"/"мені") does not lock the phrase, and goes to Ukrainian when the phrase reads
    /// as Ukrainian alone. On since its gate passed together with <see cref="SiblingEvidenceSkipsNearMiss"/>
    /// and <see cref="PhraseTracker.SiblingPairsStillProtect"/>, and only with them
    /// (openspec/changes/ukrainian-on-the-russian-layout, design decision 7; tasks 3.1 to 3.5 have the
    /// figures). Off restores the earlier locking exactly.
    /// </summary>
    public static bool SiblingPairsUkOnRu { get; set; } = true;

    /// <summary>The mirror: Russian typed on the Ukrainian layout ("сіном"/"сыном"). Gated on its own; on, with the same two constraints.</summary>
    public static bool SiblingPairsRuOnUk { get; set; } = true;

    /// <summary>
    /// Constraint the gate required (ukrainian-on-the-russian-layout, 3.4): a word spelled the same on both
    /// layouts and real only in the sibling is not evidence for the sibling when the typed language holds a
    /// word one edit away. That is what a fumble looks like: `мого` beside `много`, `дивился` beside
    /// `дивилися`. Such a word is kept as a typo exactly as with the rule off. On: without it, both damage
    /// counts moved in both directions (task 3.4).
    /// </summary>
    public static bool SiblingEvidenceSkipsNearMiss { get; set; } = true;

    /// <summary>Whether the sibling-pair rule runs for words typed on a layout of <paramref name="typedLang"/>.</summary>
    public static bool SiblingPairsFollowThePhrase(string typedLang) =>
        typedLang == "ru" ? SiblingPairsUkOnRu : typedLang == "uk" && SiblingPairsRuOnUk;

    /// <summary>
    /// What a kept word means for the phrase. Both apps and the typing simulation ask this instead of
    /// building the kind themselves, so the three cannot drift apart.
    ///
    /// With the sibling-pair rule off for <paramref name="typedLang"/>, exactly the kinds the apps used
    /// to build: a real word of the typed language that settles the phrase locks it; a word of no
    /// language is unrecognised; a word kept as a typo remembers what it read as; anything else is
    /// neutral. With it on, a real word of the typed language is also read on the sibling layout: the
    /// same text real in both (`ноутбук`) is neutral but still guards the phrase (`так`, too short
    /// to settle it, is plain neutral), a different text real there (`мены`/`мені`) is a
    /// sibling pair, and only a word real in the typed language alone locks. A word spelled the same
    /// on both layouts and real only in the sibling (`прогулянку` on the Russian layout) locks the
    /// phrase to the sibling, without moving the layout itself.
    /// </summary>
    public PhraseTracker.WordKind KeptKind(IReadOnlyList<TypedKey> keys, Outcome.Keep keep, string shown, string typedLang)
    {
        var sibling = PhraseTracker.SiblingOf(typedLang);
        var rule = sibling is not null && SiblingPairsFollowThePhrase(typedLang);

        if (keep.ValidInCurrent && SettlesPhrase(shown))
        {
            if (rule && SiblingLayoutOf(sibling!) is Layout sl && _layouts.Render(keys, sl) is string other
                && IsWord(other, sibling!))
                return SoftGates.LetterCore(other).ToLowerInvariant() == SoftGates.LetterCore(shown).ToLowerInvariant()
                    ? new PhraseTracker.WordKind.Neutral(typedLang)
                    : new PhraseTracker.WordKind.SiblingPair(typedLang, sibling!);
            return new PhraseTracker.WordKind.Locked(typedLang);
        }
        if (keep.Reason == KeepReason.NotAWordAnywhere) return new PhraseTracker.WordKind.Unrecognised(typedLang);
        if (keep.WouldBe is Winner wouldBe)
            return rule && keep.SameText && keep.Reason == KeepReason.SameTextUncorroborated && wouldBe.Lang == sibling
                   && !(SiblingEvidenceSkipsNearMiss
                        && TypoGuard.NearMiss(SoftGates.LetterCore(shown).ToLowerInvariant(), typedLang, _dict))
                ? new PhraseTracker.WordKind.Locked(sibling!)
                : new PhraseTracker.WordKind.KeptAsTypo(wouldBe.Lang, keep.SameText);
        return new PhraseTracker.WordKind.Neutral();
    }

    /// <summary>The first installed layout of <paramref name="lang"/>, the one a correction toward it renders through.</summary>
    public Layout? SiblingLayoutOf(string lang) =>
        _layouts.InstalledLayouts().FirstOrDefault(l => l.Lang is string ll && Two(ll) == lang);

    /// <summary>
    /// Which candidate an ambiguous word resolves to. The phrase lock wins when it is one of the
    /// candidates; when it is not — the phrase reads as English and the word is Ukrainian or Russian
    /// — it says nothing about which of the two is right, and the preference decides as if there were
    /// no lock. Preference "off" with no usable lock resolves to nothing.
    /// </summary>
    public static (Winner Winner, bool ByLock)? ResolveAmbiguity(IReadOnlyList<Winner> winners,
                                                                 string? lockedLang, string preference)
    {
        if (preference == "off") return null;
        if (lockedLang is not null && winners.FirstOrDefault(w => w.Lang == lockedLang) is { } byLock)
            return (byLock, true);
        if (winners.FirstOrDefault(w => w.Lang == preference) is { } byPref) return (byPref, false);
        return null;
    }

    /// <summary>
    /// The capital-correction setting (openspec/changes/correct-two-initial-capitals), off by
    /// default. With it on, a word that only needs its layout changed ("ЗНову", Ukrainian typed on
    /// the Russian layout) also has a mistaken second capital lowered, which makes that conversion a
    /// rewrite. The app sets this from the user's setting.
    /// </summary>
    public bool RepairsLayoutOnlySlips { get; set; }

    /// <summary>
    /// The positions of <paramref name="currentCore"/> typed on a key where the current layout and
    /// the winner's disagree, when the winner is a sibling layout of the same script (uk and ru; bg
    /// with either). Null otherwise, and then the typo guard runs in full. Found by comparing the two
    /// renderings of the same keys, so no table of letters is kept: і/ы, є/э and ї/ъ fall out of the
    /// layouts themselves (openspec/changes/guard-sibling-layout-typos).
    /// </summary>
    public static Func<int, bool>? SiblingLayoutPositions(string currentCore, IReadOnlyList<Winner> winners)
    {
        if (winners.Count != 1 || currentCore.Length == 0) return null;
        var winner = SoftGates.LetterCore(winners[0].Converted).ToLowerInvariant();
        if (winner.Length != currentCore.Length) return null;
        if (!IsCyrillic(currentCore[0]) || !IsCyrillic(winner[0])) return null;
        return i => currentCore[i] != winner[i];
    }

    private static bool IsCyrillic(char c) => c >= 0x0400 && c <= 0x04FF;

    /// <summary>
    /// What was typed is word-shaped in the language being typed AND one edit from a real word of
    /// it: a slipped key in the user's own language, not another language on the wrong layout.
    /// Both halves are needed. The near miss alone fires on a third of real wrong-layout words at
    /// this length; the shape alone keeps anything pronounceable. English typed on a Cyrillic
    /// layout is mostly letter mash and fails the shape. A language whose shape is unknown (no
    /// vowel set) is treated as a fumble: the old, cautious answer.
    /// </summary>
    private bool LooksLikeAFumbleOfThePhrase(string core, string lang)
    {
        var vowels = _dict.Vowels(lang);
        if (vowels.Length == 0) return true;
        return WordShape.IsPlausible(core, vowels, lang) && TypoGuard.NearMiss(core, lang, _dict);
    }

    private sealed record Candidate(string LayoutId, string Lang, string Text, bool IsValid);

    private static string Two(string lang) => lang.Length <= 2 ? lang : lang.Substring(0, 2);

    /// <summary>
    /// Legacy single-winner view of <see cref="Evaluate"/>: the <see cref="Decision"/> only when
    /// exactly one language matches (a <see cref="Outcome.Convert"/>), otherwise null. Ambiguous
    /// (uk↔ru) input collapses to null here — callers wanting the ambiguity use <see cref="Evaluate"/>.
    /// </summary>
    public Decision? Resolve(IReadOnlyList<TypedKey> keys, bool capsLock) =>
        Evaluate(keys, capsLock) is Outcome.Convert c ? c.Decision : null;

    /// <summary>
    /// Full evaluation: render the input through every dictionaried layout and decide.
    /// <see cref="Outcome.Keep"/> when the current layout/language can't be resolved, the word is
    /// already valid in the current language, or no other language matches; <see cref="Outcome.Convert"/>
    /// for exactly one target; <see cref="Outcome.Ambiguous"/> when several match (the caller applies
    /// the preferred-language / phrase-lock policy); <see cref="Outcome.Defer"/> when a target matched
    /// but the word is too short for that to mean anything on its own.
    /// </summary>
    /// <param name="phraseLang">
    /// The language the surrounding phrase has already settled into, if any (the caller's
    /// <c>PhraseTracker.LockedLang</c>). It is the tie-breaker for words too short to decide alone:
    /// with it, a two-letter word converts because the phrase says so; without it, the word waits.
    /// </param>
    public Outcome Evaluate(IReadOnlyList<TypedKey> keys, bool capsLock, string? phraseLang = null) =>
        Evaluate(keys, capsLock, phraseLang, weighEvidence: true);

    /// <param name="weighEvidence">
    /// Whether the precision guards apply. They exist to stop the app acting on its own initiative
    /// when the evidence is thin, which is not the situation when the user has pressed the trigger:
    /// an explicit request is entitled to an answer even for a two-letter word, so
    /// <see cref="ManualPlan"/> turns them off.
    /// </param>
    private Outcome Evaluate(IReadOnlyList<TypedKey> keys, bool capsLock, string? phraseLang,
                             bool weighEvidence)
    {
        if (keys.Count == 0) return new Outcome.Keep();

        var layouts = _layouts.InstalledLayouts();
        var currentId = _layouts.CurrentLayoutId();
        var currentLayout = layouts.FirstOrDefault(l => l.Id == currentId);
        if (currentLayout?.Lang is null) return new Outcome.Keep(KeepReason.NoCurrentLanguage);
        var currentLang = Two(currentLayout.Lang);

        // One candidate per language (layouts of the same language collapse, preferring the valid
        // render). Validity is judged on the letter core so edge punctuation doesn't hide a word.
        var byLang = new Dictionary<string, Candidate>();
        foreach (var layout in layouts)
        {
            if (layout.Lang is null) continue;
            var lang = Two(layout.Lang);
            if (!_dict.IsAvailable(lang)) continue;
            var rendered = _layouts.Render(keys, layout);
            if (rendered is null) continue;
            // A token with no letters at all — "10", ".", "))" — is not a word anywhere, whatever the
            // dictionary says: Hunspell and NSSpellChecker both accept the empty string, and that
            // verdict used to make a number "valid in the current language" and lock the phrase to it.
            var core = SoftGates.LetterCore(rendered);
            // Under four letters the dictionary is not asked alone: its verdict must be corroborated
            // by the language's list of short words people actually type. The spell checker calls
            // `wt` an English word, which is how a Ukrainian `це` typed on the English layout came
            // back "already a word in this layout's language" and was left on screen. See ShortWords.
            var valid = core.Length > 0
                        && ShortWords.Admits(core, lang)
                        && _dict.IsValidWord(core.ToLowerInvariant(), lang);
            if (byLang.TryGetValue(lang, out var existing))
            {
                if (valid && !existing.IsValid)
                    byLang[lang] = new Candidate(layout.Id, lang, rendered, true);
            }
            else
            {
                byLang[lang] = new Candidate(layout.Id, lang, rendered, valid);
            }
        }

        if (!byLang.TryGetValue(currentLang, out var current)) return new Outcome.Keep(KeepReason.NoCurrentLanguage);

        // always-convert — an explicit user override: switch even bypassing the dictionary/vetoes.
        foreach (var cand in byLang.Values)
            if (cand.Lang != currentLang && _always.IsAlwaysConvert(SoftGates.LetterCore(cand.Text)))
                return new Outcome.Convert(new Decision(cand.LayoutId, current.Text, cand.Text));

        // Typed correctly in the current language → do nothing. Say so: a real word of the language
        // being typed in is the best evidence there is about what language this phrase is.
        if (current.IsValid) return new Outcome.Keep(KeepReason.ValidInCurrent);

        // Other languages where the input's letter core is a real word. Only the letter core is
        // validated; the whole token is re-rendered in the target on output (punctuation keys convert
        // too — the "," key is "б" on ЙЦУКЕН, etc.).
        var winners = new List<Winner>();
        foreach (var cand in byLang.Values)
        {
            if (cand.Lang == currentLang) continue;
            var core = SoftGates.LetterCore(cand.Text);
            if (!SoftGates.PassesSoftGates(core, capsLock)) continue;
            // One verdict per word per decision: the candidate already carries the dictionary's
            // answer. Re-querying here is what let the macOS spellchecker's flip-flop episodes
            // split a single evaluation against itself; Hunspell is deterministic, so on this
            // side it is parity and one query saved.
            if (!cand.IsValid) continue;
            // The text that will be typed, so a Shift slip is repaired here: "ВЫтаю" → "Вітаю".
            winners.Add(new Winner(cand.Lang, cand.LayoutId,
                                   SoftGates.RepairingShiftSlip(cand.Text, current.Text, capsLock,
                                                                RepairsLayoutOnlySlips)));
        }

        // 0 — not wrong-layout; 1 — convert; >1 — ambiguous (uk↔ru): caller applies the policy.
        // Last resort before keeping: jargon, loanwords and names validate NOWHERE, so a dictionary
        // can never rescue them — but a word typed in the wrong layout is gibberish in the layout it
        // landed in and word-shaped in the one it was meant for, and that asymmetry is checkable.
        if (winners.Count == 0) return Rescue(current, byLang, capsLock) ?? new Outcome.Keep();

        // Both guards below weigh how much the dictionary hit is actually worth, and the order between
        // them matters: the near-miss test is itself meaningless on a very short word, because almost
        // any two-letter string is one edit from one of the 160 the English dictionary accepts. Short
        // words are settled by the phrase; only longer ones are worth second-guessing as typos.
        // How far the dictionary hit can be trusted depends almost entirely on how long the word is,
        // and the two guards below cover different bands of that. Long words are checked against the
        // likelier story — that a key was missed in the language already being typed. Short words
        // cannot be checked that way at all, because at that length every string has a near miss, so
        // they are settled by the phrase around them instead.
        // Judged on the letters of the WINNER: the word it would become. The evidence is the winner's
        // dictionary hit, and a hit on two letters means nothing: "рухх" renders "he[[" whose core is
        // "he", and judging by the four typed letters converted a typo into "he[[".
        //
        // It used to be the shorter of the two sides, which also punished a short TYPED side, and
        // that is every Cyrillic word with х, ъ, ж, э, б or ю in it: "хочу" typed on the English
        // layout is "[jxe", three letters, held as too short. 15 of the 180 corpus words of four and
        // five letters typed alone on English waited for the trigger that way (December 2026). Four
        // typed symbols count as four when they become four letters. Counting every typed symbol was
        // measured too and converts typos: see LengthByWinner.
        var currentCore = SoftGates.LetterCore(current.Text).ToLowerInvariant();
        var winnerLength = winners.Min(w => SoftGates.LetterCore(w.Converted).Length);
        var coreLength = LengthByWinner ? winnerLength : Math.Min(currentCore.Length, winnerLength);
        if (weighEvidence && coreLength < NearMissTrustedFrom)
        {
            // Short enough that the near-miss cross-check below would fire on anything, so the phrase
            // arbitrates instead. Agreeing with the language already being written is corroboration;
            // contradicting it is not enough to overturn it.
            var byPhrase = phraseLang is null ? null : winners.FirstOrDefault(w => w.Lang == phraseLang);
            if (byPhrase is not null)
                return _dict.VerifyTrust(byPhrase.Lang)
                    ? new Outcome.Convert(new Decision(byPhrase.LayoutId, current.Text, byPhrase.Converted))
                    : new Outcome.Keep(KeepReason.DictionaryUntrusted);
            // The phrase has settled in another language than the winner's. Under four letters
            // that settles it. At four and five the word used to be refused outright as well, which
            // left every such word unconverted when a sentence carried on in another language
            // ("hello" after a Ukrainian word, December 2026: 0 of 63 corpus words fixed). Simply
            // letting them through converted two typos in 665 and switched the layout in the middle
            // of a Ukrainian paragraph ("рукую" → "here."). So the word converts unless it reads as
            // a fumble of the phrase's own language: 35 of 63 fixed, 0 of 665 typos converted.
            if (phraseLang is not null
                && (coreLength < UndecidableBelow || LooksLikeAFumbleOfThePhrase(currentCore, currentLang)))
                return new Outcome.Keep(KeepReason.PhraseDisagrees);

            // Nothing has settled the phrase yet. Under four characters there is no honest way to tell
            // a short Ukrainian word from a short English one, so hold the word — unconverted, but
            // with its keystrokes remembered, so the word that does settle the phrase converts this
            // one along with it. That is what stops the caution from being a plain loss of recall.
            if (coreLength < UndecidableBelow) return new Outcome.Defer(current.Text, winners);
            // Four or five characters, with nothing to contradict it: worth acting on.
        }

        // Before accepting "this is a word in another language",
        // check the likelier story: that it is a word of *this* language with one key missed. A
        // fumbled key is a simpler explanation than a keyboard that changed for one word and changed
        // back, and this is the check the resolver never had.
        //
        // Consulted only from NearMissTrustedFrom up. Four- and five-letter words fell out of the
        // block above and landed here anyway, two letters below the band the constant documents —
        // and at that length nearly every string has a real neighbour, so the guard refused 16
        // wrong-layout words and not one typo in a twelve-day macOS field log.
        //
        // Skipped too when the winner's text IS the text on screen (a Russian word typed on the
        // Ukrainian layout) AND the phrase already reads as the winner's language. Ukrainian holds a
        // cognate one edit from nearly every Russian word, so on same-text words the guard always said
        // "typo" and the layout never switched. But a Ukrainian typo is just as often a real Russian
        // word (адже→даже, програма→программа: 15 of 1,399 corpus typos), and flipping the layout on
        // those is the failure a Ukrainian writer left the app over. The phrase tells them apart.
        var sameText = winners.All(w => SoftGates.LetterCore(w.Converted).ToLowerInvariant() == currentCore);
        var phraseCorroborates = sameText && phraseLang is not null && winners.Any(w => w.Lang == phraseLang);
        // Same-text words switch only with the phrase's word for it (see the Swift twin's comment):
        // most of the corpus typos that are real Russian words are four and five letters, where no
        // guard discriminates, so this is decided before the length band and without it.
        if (weighEvidence && sameText && !phraseCorroborates)
            return new Outcome.Keep(KeepReason.SameTextUncorroborated) { WouldBe = winners.Count == 1 ? winners[0] : null };
        if (weighEvidence && coreLength >= NearMissTrustedFrom && !phraseCorroborates &&
            TypoGuard.NearMiss(currentCore, currentLang, _dict, SiblingLayoutPositions(currentCore, winners)))
            return new Outcome.Keep(KeepReason.LooksLikeATypo) { WouldBe = winners.Count == 1 ? winners[0] : null };

        // About to act on a dictionary verdict. Confirm the dictionary is still answering
        // correctly: an episode that began after the last periodic check would otherwise convert a
        // name into keyboard mash and take the layout with it. No-op where the validator cannot
        // verify itself, which is the Hunspell case.
        var trusted = winners.Where(w => _dict.VerifyTrust(w.Lang)).ToList();
        if (trusted.Count == 0) return new Outcome.Keep(KeepReason.DictionaryUntrusted);
        if (trusted.Count > 1) return new Outcome.Ambiguous(current.Text, trusted);
        return new Outcome.Convert(new Decision(trusted[0].LayoutId, current.Text, trusted[0].Converted));
    }

    /// <summary>
    /// The gibberish rescue: no dictionary validates the word in any language, so the shape of the
    /// renderings is the only evidence left. Convert only when the typed side is gibberish AND a
    /// candidate side is word-shaped — one-sided implausibility is not enough (<c>npm</c> is
    /// gibberish in English, but so is its Cyrillic rendering, so it keeps). Null when the rescue
    /// does not apply; the caller then keeps as before. A port of the macOS <c>rescue</c>,
    /// deliberately branch-for-branch comparable with it.
    /// </summary>
    private Outcome? Rescue(Candidate current, Dictionary<string, Candidate> byLang, bool capsLock)
    {
        // The dictionary path's own vetoes first, on the UN-lowercased core: the all-caps and
        // camelCase vetoes are about letter case, and lowercasing first would blind them.
        var rawCore = SoftGates.LetterCore(current.Text);
        if (!SoftGates.PassesSoftGates(rawCore, capsLock)) return null;
        var core = rawCore.ToLowerInvariant();
        if (core.Length < RescueFloor) return null;

        // Shape of the typed side. An empty vowel set means this language's shape is unknown —
        // then nothing can be called gibberish and the rescue stays out of the way (fail-open,
        // like the near-miss alphabet).
        var currentVowels = _dict.Vowels(current.Lang);
        if (currentVowels.Length == 0) return null;
        if (WordShape.IsPlausible(core, currentVowels, current.Lang)) return null;

        // Not a typo either: if the typed language holds a word one keystroke away, a fumbled key
        // stays the simpler story, exactly as on the dictionary path — and it is reported as that
        // story, not as a generic keep.
        if (TypoGuard.NearMiss(core, current.Lang, _dict)) return new Outcome.Keep(KeepReason.LooksLikeATypo);

        // The candidates that ARE word-shaped in their own language.
        var plausible = new List<Winner>();
        foreach (var cand in byLang.Values)
        {
            if (cand.Lang == current.Lang) continue;
            var candVowels = _dict.Vowels(cand.Lang);
            if (candVowels.Length == 0) continue;
            var candCore = SoftGates.LetterCore(cand.Text).ToLowerInvariant();
            if (!WordShape.IsPlausible(candCore, candVowels, cand.Lang)) continue;
            plausible.Add(new Winner(cand.Lang, cand.LayoutId,
                                     SoftGates.RepairingShiftSlip(cand.Text, current.Text, capsLock,
                                                                RepairsLayoutOnlySlips)));
        }

        switch (plausible.Count)
        {
            case 0:
                return null;
            case 1:
                return new Outcome.Rescued(new Decision(plausible[0].LayoutId, current.Text, plausible[0].Converted));
            default:
                // The uk/ru pair is the ambiguity the preference setting exists for; report it the
                // same way dictionary words shared by both languages are reported. Anything wider —
                // plausible across scripts — is a coin toss, and a wrong pick costs the user the
                // sentence while a keep costs one trigger tap.
                var langs = plausible.Select(w => w.Lang).ToHashSet();
                if (langs.SetEquals(new[] { "ru", "uk" })) return new Outcome.Ambiguous(current.Text, plausible);
                return null;
        }
    }

    /// <summary>How the keys look in the current layout — the text on screen when nothing converts.</summary>
    public string? RenderCurrent(IReadOnlyList<TypedKey> keys)
    {
        var current = _layouts.InstalledLayouts().FirstOrDefault(l => l.Id == _layouts.CurrentLayoutId());
        return current is null ? null : _layouts.Render(keys, current);
    }

    /// <summary>
    /// Is this text a word of the language, as far as this resolver believes its dictionary?
    /// Punctuation around the word is ignored, and a hit under four letters counts only for a word
    /// people type (<see cref="ShortWords"/>). Used by phrase corrections before they re-render a
    /// rescued word; an unavailable dictionary answers no.
    /// </summary>
    public bool IsWord(string text, string lang)
    {
        var core = SoftGates.LetterCore(text);
        return core.Length > 0 && _dict.IsAvailable(lang)
               && ShortWords.Admits(core, lang)
               && _dict.IsValidWord(core.ToLowerInvariant(), lang);
    }

    /// <summary>How the keys look in the layout with <paramref name="layoutId"/> — used by phrase
    /// corrections to re-render defaulted words into the newly established language.</summary>
    public string? Render(IReadOnlyList<TypedKey> keys, string layoutId)
    {
        var layout = _layouts.InstalledLayouts().FirstOrDefault(l => l.Id == layoutId);
        return layout is null ? null : _layouts.Render(keys, layout);
    }

    /// <summary>
    /// Manual-trigger plan: the original render + ordered candidates to cycle through. Unlike
    /// <see cref="Resolve"/>, this is an explicit user action, so it cycles through ALL layouts that
    /// give a different render (even without a dictionary and under ambiguity); the unambiguous
    /// dictionary winner, if any, is placed first. Null if a render is impossible.
    /// </summary>
    public ManualPlan? ManualPlan(IReadOnlyList<TypedKey> keys, bool capsLock,
                                  string? preferredAmbiguityLang = null)
    {
        if (keys.Count == 0) return null;
        // Remote-desktop forwarded chars render identically in every layout — cycling is pointless.
        if (keys.Any(k => k.Char != null)) return null;

        var layouts = _layouts.InstalledLayouts();
        var currentId = _layouts.CurrentLayoutId();
        var currentLayout = layouts.FirstOrDefault(l => l.Id == currentId);
        if (currentLayout is null) return null;
        var original = _layouts.Render(keys, currentLayout);
        if (original is null) return null;

        var ordered = Rotate(layouts, currentId);
        var candidates = new List<ManualCandidate>();
        var seen = new HashSet<string> { original };
        foreach (var layout in ordered)
        {
            if (layout.Id == currentId) continue;
            var rendered = _layouts.Render(keys, layout);
            if (rendered is null || seen.Contains(rendered)) continue;
            seen.Add(rendered);
            candidates.Add(new ManualCandidate(layout.Id, rendered));
        }
        if (candidates.Count == 0) return null;

        // Put the "correct" layout first, so one tap gives it. Unambiguous → the dictionary winner;
        // ambiguous (uk↔ru) → the preferred ambiguity language, so one tap matches auto-fix.
        string? promoteLayoutId = null, promoteConverted = null;
        switch (Evaluate(keys, capsLock, phraseLang: null, weighEvidence: false))
        {
            case Outcome.Convert c:
                promoteLayoutId = c.Decision.TargetLayoutId;
                promoteConverted = c.Decision.Converted;
                break;
            case Outcome.Rescued r:
                promoteLayoutId = r.Decision.TargetLayoutId;
                promoteConverted = r.Decision.Converted;
                break;
            case Outcome.Ambiguous a when preferredAmbiguityLang is string p && p != "off":
                var w = a.Winners.FirstOrDefault(x => x.Lang == p);
                if (w is not null) { promoteLayoutId = w.LayoutId; promoteConverted = w.Converted; }
                break;
        }
        if (promoteLayoutId is not null)
        {
            var idx = candidates.FindIndex(c => c.TargetLayoutId == promoteLayoutId);
            var byLayout = idx >= 0;
            if (idx < 0)
                idx = candidates.FindIndex(c => string.Equals(c.Converted, promoteConverted,
                                                              StringComparison.InvariantCultureIgnoreCase));
            if (idx >= 0)
            {
                // The winner's text, not the rendering: they differ only when the winner had a Shift
                // slip repaired ("ВЫтаю" → "Вітаю"), and one tap should give what auto-fix would.
                var w = byLayout && promoteConverted is not null
                    ? candidates[idx] with { Converted = promoteConverted }
                    : candidates[idx];
                candidates.RemoveAt(idx);
                candidates.Insert(0, w);
            }
        }

        return new ManualPlan(original, currentId, candidates);
    }

    /// <summary>The layouts rotated to start right AFTER <paramref name="afterId"/>.</summary>
    private static IReadOnlyList<Layout> Rotate(IReadOnlyList<Layout> layouts, string afterId)
    {
        var i = -1;
        for (var j = 0; j < layouts.Count; j++)
            if (layouts[j].Id == afterId) { i = j; break; }
        if (i < 0) return layouts;

        var res = new List<Layout>(layouts.Count);
        for (var j = i + 1; j < layouts.Count; j++) res.Add(layouts[j]);
        for (var j = 0; j <= i; j++) res.Add(layouts[j]);
        return res;
    }
}
