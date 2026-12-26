import Foundation

/// N-way layout detection: generalizes the 2-way `LayoutDetector.decide` from a pair to any number
/// of installed layouts (e.g. EN + UK + RU). The typed keycodes are rendered through EVERY layout
/// that has a system dictionary, and the word is validated in that layout's language.
/// Precision-first: switch only when there is exactly one target language.
///
/// Platform services arrive through `LayoutCatalog` / `DictionaryValidating` / `WordExceptionList`
/// so the decision logic is assertable without the app, its permissions, or the machine's
/// particular set of installed layouts.
@MainActor
public final class NWayResolver {

    private let catalog: LayoutCatalog
    private let dict: DictionaryValidating
    private let exceptions: WordExceptionList

    /// The capital-correction setting (openspec/changes/correct-two-initial-capitals), off by
    /// default. With it on, a word that only needs its layout changed (`ЗНову`, Ukrainian typed on
    /// the Russian layout) also has a mistaken second capital lowered, which makes that conversion
    /// a rewrite. The app sets this from the user's setting.
    public var repairsLayoutOnlySlips = false

    public init(catalog: LayoutCatalog, dict: DictionaryValidating, exceptions: WordExceptionList) {
        self.catalog = catalog
        self.dict = dict
        self.exceptions = exceptions
    }

    /// The positions of `currentCore` typed on a key where the current layout and the winner's
    /// disagree, when the winner is a sibling layout of the same script (uk and ru; bg with either).
    /// nil otherwise, and then the typo guard runs in full. Found by comparing the two renderings
    /// of the same keys, so no table of letters is kept: і/ы, є/э and ї/ъ fall out of the layouts
    /// themselves (openspec/changes/guard-sibling-layout-typos).
    static func siblingLayoutPositions(_ currentCore: String, winners: [Winner]) -> ((Int) -> Bool)? {
        guard winners.count == 1 else { return nil }
        let typed = Array(currentCore)
        let winner = Array(SoftGates.letterCore(Array(winners[0].converted)).lowercased())
        guard !typed.isEmpty, typed.count == winner.count,
              isCyrillic(typed[0]), isCyrillic(winner[0]) else { return nil }
        return { typed[$0] != winner[$0] }
    }

    private static func isCyrillic(_ c: Character) -> Bool {
        c.unicodeScalars.first.map { (0x0400...0x04FF).contains($0.value) } ?? false
    }

    /// What was typed is word-shaped in the language being typed AND one edit from a real word of
    /// it: a slipped key in the user's own language, not another language on the wrong layout.
    /// Both halves are needed. The near miss alone fires on a third of real wrong-layout words at
    /// this length; the shape alone keeps anything pronounceable. English typed on a Cyrillic
    /// layout is mostly letter mash and fails the shape. A language whose shape is unknown (no
    /// vowel set) is treated as a fumble: the old, cautious answer.
    private func looksLikeAFumbleOfThePhrase(_ core: String, lang: String) -> Bool {
        let vowels = dict.vowels(lang)
        guard !vowels.isEmpty else { return true }
        return WordShape.isPlausible(core, vowels: vowels, lang: lang)
            && TypoGuard.nearMiss(core, lang: lang, dict: dict)
    }

    /// One candidate: layout + its language + how the input looks in it + whether the word is valid.
    private struct Candidate {
        let layoutID: String
        let lang: String      // 2-letter code (ru/uk/en…)
        let string: String    // keycodes read in this layout
        let isValid: Bool     // string is a real word in the language dictionary
        /// False while the language's dictionary is quarantined: the rendering is real, the
        /// verdict is not. Such a candidate never wins, but it is not dropped either — see
        /// `contested(by:)`.
        var isTrusted: Bool = true
    }

    /// Decision: which layout to switch to and what text to type. nil — leave as is.
    public struct Decision {
        public let targetLayoutID: String
        public let lang: String      // 2-letter code of the target language
        public let original: String
        public let converted: String

        public init(targetLayoutID: String, lang: String, original: String, converted: String) {
            self.targetLayoutID = targetLayoutID
            self.lang = lang
            self.original = original
            self.converted = converted
        }

        /// The winning rendering is the text already on screen — a Russian word typed on the
        /// Ukrainian layout, or the reverse. Nothing needs erasing or retyping; only the layout
        /// moves, so the caller must not run the rewrite for it.
        public var isLayoutOnly: Bool { original == converted }
    }

    /// One language that validates the typed word (returned when more than one does).
    public struct Winner {
        public let lang: String
        public let layoutID: String
        public let converted: String
    }

    /// Why a word was left alone. Every one of these is a decision, and every one is invisible on
    /// screen — so unless it is written down, a guard working perfectly and a guard that never ran
    /// leave behind identical evidence.
    public enum KeepReason: String {
        /// Not a word in any installed language — ordinary for names, code, and typing in progress.
        case notAWordAnywhere
        /// A real word of the language it was typed in. Nothing to fix, and it settles the phrase.
        case validInCurrent
        /// The current layout, or its language, could not be determined.
        case noCurrentLanguage
        /// It reads as another language, but the language being typed holds a word one keystroke
        /// away, so a fumbled key is the simpler explanation. This is the guard that stops typos.
        case looksLikeATypo
        /// Too short to decide alone, and it disagrees with the language the phrase settled into.
        case phraseDisagrees
        /// The dictionary that produced the winner failed its canaries when asked to confirm, so
        /// its verdict is not evidence right now. Doing nothing beats converting a name into mash.
        case dictionaryUntrusted
        /// Spelled identically in a sibling language (a Russian word on the Ukrainian layout, or the
        /// reverse), and the phrase does not read as that language. Only the layout could move, and
        /// a Ukrainian typo is a real Russian word as often as not — so without the phrase's word
        /// for it, the layout stays.
        case sameTextUncorroborated
        /// A real word on a transliterating layout that is not a target (Bulgarian Phonetic). The
        /// user may well have meant it, so it is not handed to another language instead: measured,
        /// Bulgarian typed on Phonetic with Ukrainian active became English transliteration
        /// (`няколко` → `nqkolko`) for 67 of 195 words when the layout was simply dropped.
        case claimedByTransliteratingLayout
    }

    /// Full evaluation result. `.ambiguous` carries every validating language so the caller
    /// can resolve it by the preferred-language setting / phrase lock (phrase-aware-ambiguity);
    /// `resolve` collapses it to nil for callers that only care about the unambiguous case.
    public enum Outcome {
        case keep(KeepReason)
        case convert(Decision)
        case ambiguous(original: String, winners: [Winner])
        /// The input reads as another language, but on evidence too weak to act on: a word of two or
        /// three letters, where a dictionary hit means almost nothing. The caller leaves the text
        /// alone and records the keystrokes as defaulted to the current language, so the next word
        /// that does settle the phrase converts this one along with it.
        case held(original: String, winners: [Winner])
        /// No dictionary knows this word, but the typed rendering is gibberish in the typed
        /// language while exactly one candidate is a plausible word shape in its own — jargon or a
        /// name typed in the wrong layout (`Лншм` → `Kyiv`). Weaker evidence than a dictionary hit:
        /// the caller converts but records the word as *defaulted*, not locked, so the phrase can
        /// still overrule it. When several languages of one script are plausible (uk/ru, bg/uk) the
        /// outcome is `.ambiguous` instead, and the ambiguity preference decides, exactly as for
        /// shared dictionary words.
        case rescued(Decision)
    }

    /// Languages whose transliterating layouts (Russian Phonetic, Ukrainian QWERTY) stay automatic-fix
    /// targets. They were targets before transliteration was detected, and their measured cost —
    /// English typo conversions 0.26% → 1.22% and 0.74% — is recorded in
    /// `openspec/changes/detect-chosen-language-combinations` for a separate decision, because
    /// taking auto-fix away from people who use it today is not a side effect to ship quietly.
    public static let transliterationExempt: Set<String> = ["ru", "uk"]

    /// Layouts already reported as skipped, so the log says it once per session, not per word.
    private var skippedTransliterating: Set<String> = []

    /// Shorter than this, a dictionary hit carries no information: a quarter of all two-letter Latin
    /// strings are in the English dictionary — `ft`, `bf`, `kw`, `lb` — mostly abbreviations. Words
    /// this short are handed to the phrase around them instead of being decided here.
    public static let undecidableBelow = 4

    /// Whether a word's length is the letter count of the word it would become (true), or the
    /// shorter of that and the letters as typed (the rule before December 2026). A switch so the
    /// measurement can print both columns (the Windows `TypingSimulationTests.Words_typed_alone`);
    /// rerun it before changing this.
    nonisolated(unsafe) public static var lengthByWinner = true

    /// The length from which `TypoGuard.nearMiss` is worth listening to. It asks whether *any*
    /// one-edit neighbour is real, and a word has roughly (alphabet x 2 x length) neighbours, so on
    /// short words it fires on everything. Measured on the Windows port against genuine wrong-layout
    /// typing: 100% false alarms at two letters, 30-40% at four, and 0% from six up, both directions.
    public static let nearMissTrustedFrom = 6

    /// The gibberish rescue acts only from this length up. A rescue candidate carries even less
    /// evidence than a short dictionary hit (no dictionary vouches for it at all), but the words
    /// that motivated the feature — `апка`, `айді`, `Лншм` — are four letters, and below four the
    /// shape signals stop meaning anything: almost any 2–3-letter cluster is a legitimate
    /// abbreviation in one of the languages (`хз`, `пн`, `msg`, `pwd`). Measured in
    /// `RescueQualityTests` against the checked-in fixture.
    public static let rescueFloor = 4

    /// Does a word that is valid in the language being typed carry enough letters to settle what
    /// language the phrase is in? From `undecidableBelow` up, yes — nothing the app sees is stronger.
    /// Below it, no: the dictionaries accept single letters and two-letter abbreviations (`e`, `z`,
    /// `wt`, `ye`), and in a field log those locked the phrase to English 35 times and then had
    /// four- and five-letter Ukrainian words refused as "disagreeing" with it. The same floor the
    /// other direction already uses, for the same reason.
    public static func settlesPhrase(_ shownText: String) -> Bool {
        SoftGates.letterCore(Array(shownText)).count >= undecidableBelow
    }

    /// Ukrainian typed on the Russian layout: a kept word real in both languages with different
    /// spellings (`мены`/`мені`) does not lock the phrase, and goes to Ukrainian when the phrase reads
    /// as Ukrainian alone. On, together with `siblingEvidenceSkipsNearMiss` and
    /// `PhraseTracker.siblingPairsStillProtect`, and only with them: the gate passed only for that
    /// combination, measured on the Windows port (openspec/changes/ukrainian-on-the-russian-layout,
    /// design decision 7). Off restores the earlier locking exactly.
    nonisolated(unsafe) public static var siblingPairsUkOnRu = true

    /// The mirror: Russian typed on the Ukrainian layout (`сіном`/`сыном`). Gated on its own; on, with
    /// the same two constraints.
    nonisolated(unsafe) public static var siblingPairsRuOnUk = true

    /// A word spelled the same on both layouts and real only in the sibling is not evidence for the
    /// sibling when the typed language holds a word one edit away. That is what a fumble looks like:
    /// `мого` beside `много`, `дивился` beside `дивилися`. Such a word is kept as before.
    nonisolated(unsafe) public static var siblingEvidenceSkipsNearMiss = true

    /// Whether the sibling-pair rule runs for words typed on a layout of `typedLang`.
    public static func siblingPairsFollowThePhrase(_ typedLang: String) -> Bool {
        typedLang == "ru" ? siblingPairsUkOnRu : typedLang == "uk" && siblingPairsRuOnUk
    }

    /// What a kept word means for the phrase. The app asks this instead of building the kind itself,
    /// so the two ports file kept words alike.
    ///
    /// With the sibling-pair rule off for `typedLang`, exactly the kinds the app used to build: a real
    /// word of the typed language that settles the phrase locks it, a word of no language is
    /// unrecognised, anything else is neutral. With it on, a real word of the typed language is also
    /// read on the sibling layout: the same text real in both (`ноутбук`) is `shared`, a different text
    /// real there (`мены`/`мені`) is a sibling pair, and only a word real in the typed language alone
    /// locks. A word spelled the same on both layouts and real only in the sibling (`прогулянку` on the
    /// Russian layout) locks the phrase to the sibling, without moving the layout itself, unless the
    /// typed language holds a word one edit from it.
    public func keptKind(keys: [TypedKey], reason: KeepReason, shown: String, typedLang: String)
        -> PhraseTracker.WordKind {
        let sibling = PhraseTracker.siblingOf(typedLang)
        let rule = sibling != nil && Self.siblingPairsFollowThePhrase(typedLang)
        let shownCore = SoftGates.letterCore(Array(shown)).lowercased()
        // The keys read on the sibling layout, when that is a real word there.
        func siblingWord() -> String? {
            guard let sibling, let layout = siblingLayout(of: sibling),
                  let other = rendered(keys, in: layout.id), isWord(other, lang: sibling) else { return nil }
            return other
        }

        if reason == .validInCurrent, Self.settlesPhrase(shown) {
            if rule, let sibling, let other = siblingWord() {
                return SoftGates.letterCore(Array(other)).lowercased() == shownCore
                    ? .shared(lang: typedLang)
                    : .siblingPair(typed: typedLang, other: sibling)
            }
            return .locked(lang: typedLang)
        }
        if reason == .notAWordAnywhere { return .unrecognised(lang: typedLang) }
        if rule, reason == .sameTextUncorroborated, let sibling, let other = siblingWord(),
           SoftGates.letterCore(Array(other)).lowercased() == shownCore,
           !(Self.siblingEvidenceSkipsNearMiss && TypoGuard.nearMiss(shownCore, lang: typedLang, dict: dict)) {
            return .locked(lang: sibling)
        }
        return .neutral
    }

    /// The first installed layout of `lang`, the one a correction toward it renders through.
    public func siblingLayout(of lang: String) -> Layout? {
        catalog.installedLayouts().first { String($0.lang.prefix(2)) == lang }
    }

    /// Which candidate an ambiguous word resolves to. The phrase lock wins when it is one of the
    /// candidates; when it is not — the phrase reads as English and the word is Ukrainian or Russian
    /// — it says nothing about which of the two is right, and the preference decides as if there
    /// were no lock. `preference == "off"` with no usable lock resolves to nothing. `byLock` says
    /// which rule chose, for the log.
    public static func resolveAmbiguity(winners: [Winner], lockedLang: String?, preference: String)
        -> (winner: Winner, byLock: Bool)? {
        guard preference != "off" else { return nil }
        if let lockedLang, let w = winners.first(where: { $0.lang == lockedLang }) {
            return (w, true)
        }
        if let w = winners.first(where: { $0.lang == preference }) { return (w, false) }
        return nil
    }

    /// Whether a lone held word may settle on the strength of having no vowel in the language it
    /// was typed in (`щт` for "on", `Рш` for "Hi"). OFF, and the reason is a number that has moved:
    /// measured against `VowelLessFixture` with the real dictionaries, the rule first converted 18
    /// of 76 legitimate vowel-less abbreviations — 11 same-text uk→ru flips (хз, пн, вт, чт, пт,
    /// сб, др, мб, тчк, тк) and 7 dictionary junk on two- and three-letter strings (смс→`cvc`,
    /// тг→`nu`, мс→`vc`, dst→`вые`, tl→`ед`). Excluding same-text winners, as the predicate
    /// below does, left 8; the short-word allow-list then took the junk winners out and left **2**,
    /// both of them `см` (centimetre) reading as `cv`, which is on the English list because people
    /// do type CV. The bar for a rule that trades precision on the shortest words the app touches
    /// is zero, and tuning the list to reach it would be tuning the evidence — so it stays off. The
    /// Windows port measured 0/76 and switched the rule on in 0.7.0. The measurement stays in the
    /// suite (`VowelLessHeldWordMeasurement` prints it) so the number is re-read whenever the
    /// dictionaries change.
    ///
    /// **That fixture was not enough, and switching this on needs more than it reading zero.** It
    /// did not hold `шт`, and on Windows the rule turned a user's "2 шт" into "2 in" 22 times in two
    /// days. The fixture's tokens are now the production table `VowelLessAbbreviations`, which the
    /// predicate consults (so `см` no longer converts either). On Windows the evidence is an
    /// enumeration of every string the rule can convert (`VowelLessEnumerationTests`); the same
    /// enumeration has to be run against this port's dictionary before the constant moves.
    public static let vowelLessHeldWordEnabled = false

    /// The vowel-less held-word rule as a predicate: a held word reading as exactly one language,
    /// whose rendering differs from what was typed (a same-text sibling-language hit is not
    /// evidence of noise), which has no vowel of the typed language, and which is not a known
    /// vowel-less abbreviation of it (`VowelLessAbbreviations`: `шт`, `кг`, `пн`). `enabled`
    /// defaults to the switch above; tests pass `true` to exercise the predicate itself.
    public static func heldWordSettlesAlone(original: String, winners: [Winner], typedLang: String,
                                            typedVowels: String,
                                            enabled: Bool = vowelLessHeldWordEnabled) -> Bool {
        guard enabled, winners.count == 1 else { return false }
        let core = SoftGates.letterCore(Array(original)).lowercased()
        guard SoftGates.letterCore(Array(winners[0].converted)).lowercased() != core else { return false }
        guard !VowelLessAbbreviations.contains(core, lang: typedLang) else { return false }
        return !WordShape.hasVowel(core, vowels: typedVowels)
    }

    /// Legacy single-winner view of `evaluate` — nil unless exactly one language matches.
    public func resolve(keys: [TypedKey], capsLock: Bool) -> Decision? {
        if case .convert(let d) = evaluate(keys: keys, capsLock: capsLock) { return d }
        return nil
    }

    /// Renders the input through all layouts-with-dictionary and picks the target.
    /// `.keep` if: the layout/language can't be determined; the word is valid in the
    /// current language; no other language matches. `.ambiguous` when several do.
    /// - Parameter phraseLang: the language the surrounding phrase has already settled into, if any
    ///   (the caller's `PhraseTracker.lockedLang`). It is the tie-breaker for words too short to
    ///   decide alone: with it a two-letter word converts because the phrase says so; without it the
    ///   word waits for one that can settle the question.
    /// - Parameter weighEvidence: whether the precision guards apply. They exist to restrain the app
    ///   from acting on thin evidence of its own initiative, which is not the situation when the user
    ///   has pressed the trigger — an explicit request is entitled to an answer even for a two-letter
    ///   word, so `manualPlan` turns them off.
    public func evaluate(keys: [TypedKey], capsLock: Bool,
                         phraseLang: String? = nil, weighEvidence: Bool = true) -> Outcome {
        guard !keys.isEmpty else { return .keep(.notAWordAnywhere) }

        let layouts = catalog.installedLayouts()
        let currentID = catalog.currentLayoutID()
        guard let currentLayout = layouts.first(where: { $0.id == currentID }) else {
            CoreLog.write("nway: nil — current layout not resolvable (id=\(currentID.components(separatedBy: ".").last ?? "?"), installed=\(layouts.count))")
            return .keep(.noCurrentLanguage)
        }
        let currentLang = String(currentLayout.lang.prefix(2))

        // One candidate per language (several layouts of the same language — e.g. US/ABC — are
        // collapsed, preferring the valid and canonical one). Skip languages without a system dictionary.
        // Validity is judged on the letter "core" — edge punctuation/digits stripped — so that a
        // trailing "!" or a leading "(" doesn't hide an otherwise-valid word.
        var byLang: [String: Candidate] = [:]
        var claimedBy: [String] = []   // excluded transliterating layouts on which this is a word
        for layout in layouts {
            let lang = String(layout.lang.prefix(2))
            // What is on screen is the current layout's rendering; a sibling layout of the same
            // language must not speak for it when the two type different letters.
            if currentLayout.transliterates, lang == currentLang, layout.id != currentID { continue }
            if layout.transliterates, layout.id != currentID, !Self.transliterationExempt.contains(lang) {
                if skippedTransliterating.insert(layout.id).inserted {
                    CoreLog.write("nway: \(layout.id.components(separatedBy: ".").last ?? "?") transliterates Latin,"
                                  + " not an automatic-fix target (manual trigger still reaches it)")
                }
                // Not a target — but still a witness. Dropping it outright let the rest of the field
                // claim words the user typed on it.
                if dict.isAvailable(lang), let r = rendered(keys, in: layout.id) {
                    let core = SoftGates.letterCore(Array(r))
                    if !core.isEmpty, ShortWords.admits(core, lang: lang), Contractions.admits(core, lang: lang),
                       dict.isValidWord(core.lowercased(), lang: lang) {
                        claimedBy.append("\(lang):'\(r)'")
                    }
                }
                continue
            }
            guard let rendered = rendered(keys, in: layout.id) else { continue }
            guard dict.isAvailable(lang) else {
                // A quarantined dictionary takes its verdict out of the decision, not its
                // language. The candidate stays, marked untrusted and never valid, so that a
                // word it might have claimed is not handed to the sibling language by default.
                if dict.isQuarantined(lang), byLang[lang] == nil {
                    byLang[lang] = Candidate(layoutID: layout.id, lang: lang, string: rendered,
                                             isValid: false, isTrusted: false)
                }
                continue
            }
            // A token with no letters at all — "10", ".", "))" — is not a word anywhere, whatever the
            // dictionary says: NSSpellChecker and Hunspell both accept the empty string, and that
            // verdict used to make a number "valid in the current language" and lock the phrase to
            // it (field log 2026-09: "10" locked English, then хвилин was refused as disagreeing).
            let core = SoftGates.letterCore(Array(rendered))
            // Under four letters the dictionary is not asked alone: its verdict must be corroborated
            // by the language's list of short words people actually type. `NSSpellChecker` calls `wt`
            // an English word, which is how a Ukrainian `це` typed on the English layout came back
            // "already a word in this layout's language" and was left on screen. See `ShortWords`.
            // An English apostrophe word must also be one English grammar makes: the spell checker
            // accepts `fr'd` and `l'ed`, which is what Bulgarian `ч` on the apostrophe key renders as.
            let valid = !core.isEmpty
                && ShortWords.admits(core, lang: lang)
                && Contractions.admits(core, lang: lang)
                && dict.isValidWord(core.lowercased(), lang: lang)
            if let existing = byLang[lang] {
                if valid && !existing.isValid {   // a valid render outweighs any other
                    byLang[lang] = Candidate(layoutID: layout.id, lang: lang, string: rendered, isValid: true)
                }
            } else {
                byLang[lang] = Candidate(layoutID: layout.id, lang: lang, string: rendered, isValid: valid)
            }
        }

        // Compact candidate dump for diagnosing "keep" decisions (only built when debug log is on).
        let dump = byLang.values
            .sorted { $0.lang < $1.lang }
            .map { "\($0.lang):'\($0.string)'\($0.isValid ? " VALID" : "")\($0.isTrusted ? "" : " QUARANTINED")" }
            .joined(separator: " ")

        guard let current = byLang[currentLang] else {
            CoreLog.write("nway: nil — no candidate for current lang \(currentLang) [\(dump)]")
            return .keep(.noCurrentLanguage)
        }
        // always-convert — an EXPLICIT user override: if some other language's letter core is in
        // the "always convert" list, switch there even bypassing the dictionary and vetoes.
        for cand in byLang.values where cand.lang != currentLang {
            if exceptions.isAlwaysConvert(SoftGates.letterCore(Array(cand.string))) {
                CoreLog.write("nway: always-convert exception → \(cand.lang) [\(dump)]")
                return .convert(Decision(targetLayoutID: cand.layoutID, lang: cand.lang,
                                         original: current.string, converted: cand.string))
            }
        }

        // Typing in a language whose dictionary is lying: whether this is a real word of it cannot
        // be known, and "not valid here" is the premise of every conversion below. Nothing moves.
        if !current.isTrusted {
            CoreLog.write("nway: nil — \(currentLang) dictionary is quarantined, cannot judge the word [\(dump)]")
            return .keep(.dictionaryUntrusted)
        }

        // Typed correctly in the current language (its letter core is a real word) → do nothing.
        // Report it, rather than merely returning: a real word of the language being typed in is the
        // best evidence the app ever gets about what language this phrase is, and the caller pins it.
        if current.isValid {
            CoreLog.write("nway: nil — '\(current.string)' is a valid \(currentLang) word [\(dump)]")
            return .keep(.validInCurrent)
        }

        if !claimedBy.isEmpty {
            CoreLog.write("nway: nil — a word on a phonetic layout that is not a target"
                          + " (\(claimedBy.joined(separator: " "))) [\(dump)]")
            return .keep(.claimedByTransliteratingLayout)
        }

        // Other languages where the input's letter core is a real word. Only the LETTER core is
        // validated (edge punctuation/digits trimmed), but the whole token is re-rendered in the
        // target layout on output — punctuation keys convert too (the "/" key is "." on the RU/UK
        // PC layouts, the "," key is "б", etc.), because the keystrokes were meant for that layout.
        var winners: [Winner] = []
        for cand in byLang.values where cand.lang != currentLang {
            let core = SoftGates.letterCore(Array(cand.string))
            guard SoftGates.passes(core, capsLock: capsLock) else { continue }
            // One verdict per word per decision: the candidate already carries the dictionary's
            // answer, and asking again bought nothing except the chance to disagree with it —
            // NSSpellChecker demonstrably flip-flops within one evaluation during its bad
            // episodes, which produced logs whose dump said VALID while the outcome said no
            // winner ('Привіт!', 'відгуки', 2026-07..08).
            guard cand.isValid else { continue }
            // The text that will be typed, so a Shift slip is repaired here: `ВЫтаю` → `Вітаю`.
            winners.append(Winner(lang: cand.lang, layoutID: cand.layoutID,
                                  converted: SoftGates.repairingShiftSlip(cand.string, typed: current.string,
                                                                          capsLock: capsLock,
                                                                          evenIfLayoutOnly: repairsLayoutOnlySlips)))
        }
        // 0 — not wrong-layout. >1 — ambiguous (uk↔ru): reported as such so the caller can
        // apply the preferred-language / phrase-lock policy (phrase-aware-ambiguity).
        if winners.isEmpty {
            // Last resort before keeping: jargon, loanwords and names validate NOWHERE, so a
            // dictionary can never rescue them — but a word typed in the wrong layout is gibberish
            // in the layout it landed in and word-shaped in the one it was meant for, and that
            // asymmetry is checkable. Runs with every gate the dictionary path has, plus its own.
            if let rescue = rescue(current: current, byLang: byLang, capsLock: capsLock, dump: dump) {
                return rescue
            }
            CoreLog.write("nway: nil — no valid target language [\(dump)]")
            return .keep(.notAWordAnywhere)
        }

        // A winner is only a winner against the field that could answer. If a quarantined language
        // renders these keys as something word-shaped, it might have claimed the word too — uk and
        // ru spell most shared words identically — and with a healthy dictionary that would have
        // been an ambiguity for the preference setting, not a win. The phrase may still speak for
        // the winner: a run of real words in its language is evidence the quarantine does not touch.
        let contesting = contested(by: byLang, currentLang: currentLang, capsLock: capsLock)
        if !contesting.isEmpty, !winners.contains(where: { $0.lang == phraseLang }) {
            CoreLog.write("nway: nil — word-shaped in quarantined \(contesting.sorted().joined(separator: "/")),"
                          + " which cannot answer; not handing it to \(winners.map(\.lang).sorted().joined(separator: "/")) by default [\(dump)]")
            return .keep(.dictionaryUntrusted)
        }

        // How far the dictionary hit can be trusted depends almost entirely on how long the word is,
        // and the two guards below cover different bands of that. Short words cannot be cross-checked
        // for a typo at all — at that length every string has a near miss — so the phrase arbitrates.
        // Judged on the letters of the WINNER: the word it would become. The evidence is the winner's
        // dictionary hit, and a hit on two letters means nothing: "рухх" (a doubled letter on рух)
        // renders "he[[" whose core is "he", and judging by the four typed letters converted a typo
        // into "he[[".
        //
        // It used to be the shorter of the two sides, which also punished a short TYPED side.
        // Punctuation keys are letters on the other layout ([ is х, ; is ж, , is б), so "хочу" typed
        // on the English layout is "[jxe", three letters, held as too short: 15 of the 180 corpus
        // words of four and five letters typed alone on English waited for the trigger that way
        // (Windows measurement, December 2026). Four typed symbols count as four when they become
        // four letters. Counting every typed symbol converts typos; see `lengthByWinner`.
        let currentCore = SoftGates.letterCore(Array(current.string)).lowercased()
        let winnerLength = winners.map { SoftGates.letterCore(Array($0.converted)).count }.min()
            ?? currentCore.count
        let coreLength = Self.lengthByWinner ? winnerLength : min(currentCore.count, winnerLength)
        if weighEvidence && coreLength < Self.nearMissTrustedFrom {
            if let phraseLang, let byPhrase = winners.first(where: { $0.lang == phraseLang }) {
                guard dict.verifyTrust(byPhrase.lang) else {
                    CoreLog.write("nway: nil — dictionary for \(byPhrase.lang) failed its canaries,"
                                  + " not acting on it [\(dump)]")
                    return .keep(.dictionaryUntrusted)
                }
                CoreLog.write("nway: short word, phrase agrees on \(phraseLang) [\(dump)]")
                return .convert(Decision(targetLayoutID: byPhrase.layoutID, lang: byPhrase.lang,
                                         original: current.string, converted: byPhrase.converted))
            }
            // The phrase has settled in another language than the winner's. Under four letters
            // that settles it. At four and five the word used to be refused outright as well, which
            // left every such word unconverted when a sentence carried on in another language
            // (`hello` after a Ukrainian word, December 2026: 0 of 63 corpus words fixed). Simply
            // letting them through converted two typos in 665 and switched the layout in the middle
            // of a Ukrainian paragraph (`рукую` → `here.`). So the word converts unless it reads as
            // a fumble of the phrase's own language: 35 of 63 fixed, 0 of 665 typos converted
            // (measured on the Windows corpus, `Against_the_phrase_four_and_five_letters`).
            if phraseLang != nil {
                if coreLength < Self.undecidableBelow {
                    CoreLog.write("nway: nil — too short to decide, phrase reads as another language [\(dump)]")
                    return .keep(.phraseDisagrees)
                }
                if looksLikeAFumbleOfThePhrase(currentCore, lang: currentLang) {
                    CoreLog.write("nway: nil — phrase reads as another language, and this is one key from a"
                                  + " \(currentLang) word [\(dump)]")
                    return .keep(.phraseDisagrees)
                }
                CoreLog.write("nway: against the phrase, but not word-shaped in \(currentLang) [\(dump)]")
            }
            // Nothing has settled the phrase yet. Under four characters there is no honest way to
            // tell a short Ukrainian word from a short English one, so hold it — unconverted, but
            // with its keystrokes remembered, so the word that does settle the phrase converts this
            // one along with it. That is what stops the caution from being a plain loss of recall.
            if coreLength < Self.undecidableBelow {
                CoreLog.write("nway: held — too short to act on alone [\(dump)]")
                return .held(original: current.string, winners: winners)
            }
            // Four or five characters, with nothing to contradict it: worth acting on.
        }

        // Before accepting "this is a word in another language", check the likelier story: that it is
        // a word of *this* language with one key missed. A fumbled key is a simpler explanation than
        // a keyboard that changed for one word and changed back, and this check was never made.
        //
        // Consulted only from `nearMissTrustedFrom` up. Four- and five-letter words fell through the
        // block above and landed here anyway, two letters below the band the constant documents —
        // and at that length nearly every string has a real neighbour, so the guard refused Дякую,
        // Слава, давай, Лови, chat, fine… 16 wrong-layout words and not one typo in a twelve-day log.
        //
        // The same text in a sibling language — a Russian word typed on the Ukrainian layout, or the
        // reverse — is a different question from every other conversion: nothing on screen would
        // change, only the layout. Ukrainian holds a cognate one edit from nearly every Russian
        // word, so the near-miss guard always called these typos and the layout never switched; 10
        // of 10 such keeps in a field log were real Russian. But a Ukrainian typo IS a real Russian
        // word as often as not (адже→даже, слово→слов, добре→добр: 15 of 1,399 corpus typos, most of
        // them four and five letters where no guard discriminates), and flipping the layout on those
        // is the failure a Ukrainian writer left the app over. The phrase tells the two apart: a
        // Russian writer has already had a ы/э word converted and the phrase locked to ru; a
        // Ukrainian typist has not. So same-text words switch only with the phrase's word for it,
        // and then without the near-miss guard, which has nothing to add.
        let sameText = winners.allSatisfy {
            SoftGates.letterCore(Array($0.converted)).lowercased() == currentCore
        }
        let phraseCorroborates = sameText && phraseLang != nil && winners.contains { $0.lang == phraseLang }
        if weighEvidence, sameText, !phraseCorroborates {
            CoreLog.write("nway: nil — same text in \(winners.map(\.lang).sorted().joined(separator: "/")),"
                          + " phrase does not corroborate a layout switch [\(dump)]")
            return .keep(.sameTextUncorroborated)
        }
        // On a transliterating layout the guard starts lower. There a typo of the language being
        // typed reads as a Latin word letter for letter — `денс` is `dens`, `нико` is `niko` — so the
        // two explanations stop being far apart at four letters, not six. Measured on Bulgarian
        // Phonetic: 12 of 3,340 Bulgarian typos converted into English with the usual band.
        let guardFrom = currentLayout.transliterates ? Self.undecidableBelow : Self.nearMissTrustedFrom
        if weighEvidence, coreLength >= guardFrom, !phraseCorroborates {
            let miss = TypoGuard.nearMiss(currentCore, lang: currentLang, dict: dict,
                                          skipSubstitutionAt: Self.siblingLayoutPositions(currentCore, winners: winners))
            if miss.found {
                CoreLog.write("nway: nil — near miss of a \(currentLang) word, reading it as a typo [\(dump)]")
                return .keep(.looksLikeATypo)
            }
            if miss.onlyAtSkipped {
                CoreLog.write("nway: near miss only at a sibling-layout letter — not a typo [\(dump)]")
            }
        }

        // About to act on a dictionary verdict. Confirm the dictionary is still answering
        // correctly: an episode that began after the last periodic probe would otherwise convert
        // a name into keyboard mash and take the layout with it (`Natalie` → `Тфефдшу`, field log
        // 2026-08-07 — that string is nonsense in Ukrainian and the dictionary called it a word).
        let trusted = winners.filter { dict.verifyTrust($0.lang) }
        if trusted.isEmpty {
            CoreLog.write("nway: nil — dictionary for \(winners.map(\.lang).sorted().joined(separator: "/"))"
                          + " failed its canaries, not acting on it [\(dump)]")
            return .keep(.dictionaryUntrusted)
        }

        if trusted.count > 1 {
            CoreLog.write("nway: ambiguous (\(trusted.map(\.lang).sorted().joined(separator: "/"))) [\(dump)]")
            return .ambiguous(original: current.string, winners: trusted)
        }
        let winner = trusted[0]
        if sameText {
            CoreLog.write("nway: same text\(phraseCorroborates ? ", phrase agrees" : ""), layout only → \(winner.lang) [\(dump)]")
        } else {
            // The ordinary conversion used to be the one outcome with no line of its own: a field
            // log held two questionable conversions to Russian and not the word of either.
            CoreLog.write("nway: win → \(winner.lang) [\(dump)]")
        }
        return .convert(Decision(targetLayoutID: winner.layoutID, lang: winner.lang,
                                 original: current.string, converted: winner.converted))
    }

    /// The quarantined languages whose rendering of the keys could be a word of theirs: the soft
    /// gates pass and the shape is plausible. Unknown shape (no vowel set) counts as plausible —
    /// an adapter that cannot say must not let the sibling win by default.
    private func contested(by byLang: [String: Candidate], currentLang: String, capsLock: Bool) -> [String] {
        byLang.values.compactMap { cand -> String? in
            guard !cand.isTrusted, cand.lang != currentLang else { return nil }
            let core = SoftGates.letterCore(Array(cand.string))
            guard SoftGates.passes(core, capsLock: capsLock) else { return nil }
            let vowels = dict.vowels(cand.lang)
            guard vowels.isEmpty || WordShape.isPlausible(core.lowercased(), vowels: vowels, lang: cand.lang) else {
                return nil
            }
            return cand.lang
        }
    }

    /// The gibberish rescue: no dictionary validates the word in any language, so the shape of the
    /// renderings is the only evidence left. Convert only when the typed side is gibberish AND a
    /// candidate side is word-shaped — one-sided implausibility is not enough (`npm` is gibberish
    /// in English, but so is its Cyrillic rendering, so it keeps).
    ///
    /// Returns nil when the rescue does not apply; the caller then keeps as before. Every decline
    /// on the way is logged: this path exists precisely where the log used to show nothing.
    private func rescue(current: Candidate, byLang: [String: Candidate],
                        capsLock: Bool, dump: String) -> Outcome? {
        // The dictionary path's own vetoes first, on the UN-lowercased core: the all-caps and
        // camelCase vetoes are about letter case, and lowercasing first would blind them.
        let rawCore = SoftGates.letterCore(Array(current.string))
        guard SoftGates.passes(rawCore, capsLock: capsLock) else { return nil }
        let core = rawCore.lowercased()
        guard core.count >= Self.rescueFloor else {
            CoreLog.write("nway: rescue declined — below length floor [\(dump)]")
            return nil
        }

        // Shape of the typed side. An empty vowel set means this language's shape is unknown —
        // then nothing can be called gibberish and the rescue stays out of the way (fail-open,
        // like the near-miss alphabet).
        let currentVowels = dict.vowels(current.lang)
        guard !currentVowels.isEmpty else { return nil }
        if WordShape.isPlausible(core, vowels: currentVowels, lang: current.lang) {
            CoreLog.write("nway: rescue declined — '\(current.string)' is plausible \(current.lang) [\(dump)]")
            return nil
        }

        // Not a typo either: if the typed language holds a word one keystroke away, a fumbled key
        // stays the simpler story, exactly as on the dictionary path — and it is reported as that
        // story, not as a generic keep.
        if TypoGuard.nearMiss(core, lang: current.lang, dict: dict) {
            CoreLog.write("nway: rescue declined — near miss of a \(current.lang) word [\(dump)]")
            return .keep(.looksLikeATypo)
        }

        // The candidates that ARE word-shaped in their own language.
        var plausible: [Winner] = []
        for cand in byLang.values where cand.lang != current.lang {
            let candCore = SoftGates.letterCore(Array(cand.string)).lowercased()
            let candVowels = dict.vowels(cand.lang)
            guard !candVowels.isEmpty,
                  WordShape.isPlausible(candCore, vowels: candVowels, lang: cand.lang) else { continue }
            plausible.append(Winner(lang: cand.lang, layoutID: cand.layoutID,
                                    converted: SoftGates.repairingShiftSlip(cand.string, typed: current.string,
                                                                            capsLock: capsLock,
                                                                          evenIfLayoutOnly: repairsLayoutOnlySlips)))
        }

        switch plausible.count {
        case 0:
            CoreLog.write("nway: rescue declined — gibberish in every language [\(dump)]")
            return nil
        case 1:
            let w = plausible[0]
            CoreLog.write("nway: rescue → \(w.lang) — '\(current.string)' is word-shaped only there [\(dump)]")
            return .rescued(Decision(targetLayoutID: w.layoutID, lang: w.lang,
                                     original: current.string, converted: w.converted))
        default:
            // A tie within one script — uk/ru, or bg with either — is the ambiguity the preference
            // setting exists for; report it the same way dictionary words shared by several
            // languages are reported, and the preference settles it only if it is one of them.
            // Plausible across scripts is a coin toss, and a wrong pick costs the user the
            // sentence while a keep costs one trigger tap.
            let langs = Set(plausible.map(\.lang))
            if LanguageProfile.shareScript(langs) {
                CoreLog.write("nway: rescue ambiguous (\(langs.sorted().joined(separator: "/"))) — word-shaped in each [\(dump)]")
                return .ambiguous(original: current.string, winners: plausible)
            }
            CoreLog.write("nway: rescue declined — word-shaped in \(langs.sorted().joined(separator: "/")), nothing to choose [\(dump)]")
            return nil
        }
    }

    /// Render of the typed keys in the CURRENT layout — what the word looks like on screen
    /// when nothing was converted. Used by the phrase tracker's bookkeeping.
    public func renderCurrent(keys: [TypedKey]) -> String? {
        rendered(keys, in: catalog.currentLayoutID())
    }

    /// Is this text a word of the language, as far as this resolver believes its dictionary?
    /// Punctuation around the word is ignored, and a hit under four letters counts only for a word
    /// people type (`ShortWords`). Used by phrase corrections before they re-render a rescued word;
    /// an unavailable or quarantined dictionary answers no.
    public func isWord(_ text: String, lang: String) -> Bool {
        let core = SoftGates.letterCore(Array(text))
        return !core.isEmpty && dict.isAvailable(lang)
            && ShortWords.admits(core, lang: lang)
            && Contractions.admits(core, lang: lang)
            && dict.isValidWord(core.lowercased(), lang: lang)
    }

    /// Render of the typed keys in the layout with the given ID — used by phrase corrections
    /// to re-render defaulted words into the newly established language.
    public func render(keys: [TypedKey], layoutID: String) -> String? {
        rendered(keys, in: layoutID)
    }

    /// One step of the manual cycle: target layout + how the input looks in it.
    public struct ManualCandidate {
        public let targetLayoutID: String
        public let converted: String
    }

    /// Manual trigger plan: the original text (render in the current layout) + ordered
    /// candidates to cycle through. Unlike `resolve` (auto, precision-first, dictionary):
    /// this is an EXPLICIT user action, so we cycle through ALL layouts that give a different
    /// render, even without a dictionary and under ambiguity. An unambiguous dictionary winner
    /// is placed first. `nil` — if a render is impossible (no layout data; forwarded remote-desktop chars).
    public func manualPlan(keys: [TypedKey], capsLock: Bool, ambiguousLang: String)
        -> (original: String, originalLayoutID: String, candidates: [ManualCandidate])? {
        guard !keys.isEmpty else { return nil }
        // Chars forwarded through a remote desktop (keyCode 0 + char) render identically in
        // every layout — cycling over layouts is pointless. Let the caller handle it (2-way by script).
        if keys.contains(where: { $0.char != nil }) { return nil }

        let layouts = catalog.installedLayouts()
        let currentID = catalog.currentLayoutID()
        guard let currentLayout = layouts.first(where: { $0.id == currentID }),
              let original = rendered(keys, in: currentID) else {
            return nil
        }

        // Render the input in every installed layout (order as in the OS), starting from the
        // one after the current and wrapping around, so the "next" candidate is predictable.
        //
        // Dedup by text AND language, not by text alone. uk and ru spell every word built from
        // their shared letters identically, so a text-only key collapsed them into one entry and
        // made the second language unreachable — including when the collision was with the text
        // already on screen, where there was no surviving candidate to carry the other layout.
        // Keying on the language means same-language duplicates (two Russian variants) still
        // collapse, while uk/ru stay separate steps. Such a step changes the layout without
        // changing a visible character. It stays in the cycle so the sibling can be reached, but
        // behind the steps that change the screen (see the partition below).
        let currentLang = String(currentLayout.lang.prefix(2))
        let ordered = rotate(layouts, startingAfter: currentID)
        var candidates: [ManualCandidate] = []
        var seen: Set<String> = [key(original, currentLang)]   // don't re-offer what's on screen
        for layout in ordered {
            guard layout.id != currentID, let rendered = rendered(keys, in: layout.id) else { continue }
            let k = key(rendered, String(layout.lang.prefix(2)))
            guard !seen.contains(k) else { continue }
            seen.insert(k)
            candidates.append(ManualCandidate(targetLayoutID: layout.id, converted: rendered))
        }
        guard !candidates.isEmpty else { return nil }
        candidates = Self.visibleChangesFirst(candidates, onScreen: original) { $0.converted }

        // The dictionary winner (from the same punctuation-aware evaluation the auto path uses)
        // goes first, so one tap gives the "correct" layout in the typical case. Under uk/ru
        // ambiguity the preferred ambiguity language takes that spot instead — one ⌥ tap gives
        // the same answer auto-fix would.
        var promoted: (layoutID: String, lang: String, converted: String)?
        // Unguarded: the precision guards restrain the app's own initiative, and the user pressing
        // the trigger is not that. A two-letter word still gets an answer.
        switch evaluate(keys: keys, capsLock: capsLock, phraseLang: nil, weighEvidence: false) {
        case .convert(let d), .rescued(let d):
            promoted = (d.targetLayoutID, d.lang, d.converted)
        case .ambiguous(_, let winners):
            if ambiguousLang != "off", let w = winners.first(where: { $0.lang == ambiguousLang }) {
                promoted = (w.layoutID, w.lang, w.converted)
            }
        case .keep, .held:
            break
        }
        // Move the winner to the front, matching on the LAYOUT first. Text alone is not an
        // identity here: uk and ru render every word built from their shared letters identically,
        // and the language-aware dedup above deliberately keeps both, so a text match found
        // whichever came first in rotation — usually the other language. Removing that one and
        // inserting the winner listed the winner's layout twice and dropped the other language
        // from the cycle: an ⌥ tap that changed nothing on screen, and a third language that
        // could not be reached at all. A field log caught it as `RussianWin→RussianWin`.
        if let promoted {
            // The winner's text, not the rendering: they differ only when the winner had a Shift
            // slip repaired (`ВЫтаю` → `Вітаю`), and one tap should give what auto-fix would.
            if let idx = candidates.firstIndex(where: { $0.targetLayoutID == promoted.layoutID }) {
                candidates.remove(at: idx)
                candidates.insert(ManualCandidate(targetLayoutID: promoted.layoutID,
                                                  converted: promoted.converted), at: 0)
            } else if let idx = candidates.firstIndex(where: {
                          $0.converted.lowercased() == promoted.converted.lowercased()
                              && lang(of: $0.targetLayoutID, in: layouts) == promoted.lang
                      }) {
                // The winner's layout is absent because dedup collapsed it into a same-language
                // twin — `evaluate` keeps one layout per language and need not pick the one
                // rotation kept (US vs ABC, RussianWin vs Russian). Same language and same text, so
                // carry the winner's layout on the survivor instead of adding a step that would
                // look identical: `хорошо` must not leave the user typing in the wrong Russian.
                candidates.remove(at: idx)
                candidates.insert(ManualCandidate(targetLayoutID: promoted.layoutID,
                                                  converted: promoted.converted), at: 0)
            }
        }

        CoreLog.write("manual: \(candidates.count) candidate(s): " +
                      candidates.map { "\($0.targetLayoutID.components(separatedBy: ".").last ?? "?")" }.joined(separator: "→"))
        return (original, currentID, candidates)
    }

    /// Cycle steps that change the text on screen, then the ones that only change the layout,
    /// each group in the order given. With the Ukrainian layout active and Russian next in the
    /// input-source order, `п1` used to offer Russian first: the same two characters, so the tap
    /// showed nothing and a second always followed (5 of 17 triggers in a three-day field log).
    /// Run before promotion, so a same-text step the evidence points at still leads.
    public static func visibleChangesFirst<T>(_ steps: [T], onScreen: String,
                                              text: (T) -> String) -> [T] {
        steps.filter { text($0) != onScreen } + steps.filter { text($0) == onScreen }
    }

    /// Dedup key: the same text in two different languages is two different candidates.
    private func key(_ text: String, _ lang: String) -> String { lang + "\u{0}" + text }

    /// The 2-letter language of a layout id, as the dedup key and the resolver's candidates spell it.
    private func lang(of layoutID: String, in layouts: [Layout]) -> String {
        String((layouts.first { $0.id == layoutID }?.lang ?? "").prefix(2))
    }

    /// The list of layouts rotated so it starts right AFTER the layout `afterID`.
    private func rotate(_ layouts: [Layout], startingAfter afterID: String) -> [Layout] {
        guard let i = layouts.firstIndex(where: { $0.id == afterID }) else { return layouts }
        return Array(layouts[(i + 1)...]) + Array(layouts[...i])
    }

    /// How the typed keycodes look in a specific layout. For text forwarded through a
    /// remote desktop (keyCode 0 + char) every layout would give the same character,
    /// so N-way doesn't apply there — return nil (handled by the old 2-way path).
    private func rendered(_ keys: [TypedKey], in layoutID: String) -> String? {
        if keys.contains(where: { $0.char != nil }) { return nil }
        return catalog.render(keys, layoutID: layoutID)
    }
}
