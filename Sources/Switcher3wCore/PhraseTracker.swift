import Foundation

/// Phrase-level language memory for auto-conversion (phrase-aware-ambiguity).
///
/// A "phrase" is the run of evaluated words since the last hard reset (Enter/Tab/arrows/
/// mouse click/app or focus switch — the same events that reset the word buffer).
/// Words whose uk/ru ambiguity was resolved by the preference are remembered as `defaulted`;
/// when a later word is valid in exactly ONE language, the defaulted words of other languages
/// are re-converted to it in a single segment replacement. Precision-first: the tracker
/// resets on anything it can't account for exactly, and a phrase locked to one language
/// never corrects toward another.
@MainActor
public final class PhraseTracker {

    /// Re-renders a word's keystrokes into a given layout. Injected rather than reached for
    /// statically, so the tracker is assertable without layouts, dictionaries, or the app.
    private let render: (_ keys: [TypedKey], _ layoutID: String) -> String?

    /// Is this text a word of the language? Injected like the renderer (the app backs it with
    /// `NWayResolver.isWord`). Asked before a rescued word is re-rendered. Without it a rescued
    /// word is never re-rendered: the tracker cannot know the result is a word, and must not make
    /// a non-word.
    private let isWord: ((_ text: String, _ lang: String) -> Bool)?

    public init(render: @escaping (_ keys: [TypedKey], _ layoutID: String) -> String?,
                isWord: ((_ text: String, _ lang: String) -> Bool)? = nil) {
        self.render = render
        self.isWord = isWord
    }

    public enum WordKind: Equatable {
        case defaulted(lang: String)  // ambiguity resolved by preference/lock — retro-correctable
        case locked(lang: String)     // valid in exactly one language — locks the phrase
        case neutral                  // kept / valid as typed — reproduced verbatim in corrections
        /// Left alone because it is not a word in `lang`, the language of the layout it was typed on
        /// (a single letter counts: it is never judged alone). It never starts a correction, but one
        /// that already spans it converts it too — otherwise `Це все, xbv z допомогти` came out with
        /// the words on both sides converted and `чим я` stranded in Latin between them (field log,
        /// 2026-11-13; 4 of 15 corrections that fortnight).
        case unrecognised(lang: String)
        /// Converted to `lang` by the gibberish rescue: no dictionary knows the word, only its shape
        /// fits (`Ьшскщіщае` → `Microsoft`). Like `defaulted` it does not lock the phrase, and a
        /// correction toward another language may take it back. Unlike it, only when the result is a
        /// word of that language. A name is a word of no dictionary in either rendering, and
        /// re-rendering it "back" produced the keyboard mash the rescue had just removed: on Windows
        /// `Microsoft Store була` came out as `Ьшскщіщае Store була` (field log, 8 December 2026).
        case rescued(lang: String)
        /// Kept as a real word of `typed`, the language of the layout it was typed on, whose keys are
        /// just as real a word of its sibling `other`, with a different spelling: `мены` on the Russian
        /// layout is the keys of Ukrainian `мені`. Evidence for neither language, so it does not lock
        /// the phrase. When the phrase holds a word of `other` alone and none of `typed` alone, it goes
        /// to `other` (`siblingCorrection`). Recorded only while `NWayResolver.siblingPairsFollowThePhrase`
        /// holds for that direction. openspec/changes/ukrainian-on-the-russian-layout.
        case siblingPair(typed: String, other: String)
        /// A real word spelled the same in `lang`, the language it was typed in, and in its sibling
        /// (`ноутбук`), long enough to settle a phrase. Reproduced verbatim like `neutral` and no
        /// evidence for either language, but it locked the phrase before sibling pairs existed, so it
        /// still guards the judgement of the next word (`guardLang`). The Windows core files it as
        /// `Neutral(Guards: lang)`.
        case shared(lang: String)
    }

    /// The other language of a Ukrainian/Russian pair, nil for any other language.
    public static func siblingOf(_ lang: String) -> String? {
        switch lang {
        case "uk": return "ru"
        case "ru": return "uk"
        default:   return nil
        }
    }

    /// Whether the phrase holds one-language evidence for `lang` and none for its sibling: a word
    /// locked to `lang` (converted to it, or kept as a word of it alone), and no word locked to the
    /// sibling. `currentLocks` counts the word about to be recorded as locked to `lang`.
    public func siblingEvidence(for lang: String, currentLocks: Bool = false) -> Bool {
        guard let other = Self.siblingOf(lang) else { return false }
        let locks = words.compactMap { w -> String? in
            if case .locked(let l) = w.kind { return l } else { return nil }
        }
        return !locks.contains(other) && (currentLocks || locks.contains(lang))
    }

    public struct PhraseWord {
        public let keys: [TypedKey]
        public var shownText: String   // what this word looks like on screen right now
        public var spacesAfter: Int
        public var kind: WordKind
        /// For a word held as too short to decide: the languages it read as when it was held. Nil
        /// for every other word, and cleared once the word is converted. The kind alone (defaulted
        /// to the typed language) does not say whether the keys of `бути` or of `the` are waiting.
        public var heldReads: Set<String>? = nil
    }

    /// Maximum characters a correction may erase — bounds worst-case erase chains.
    public static let maxCorrectionLength = 200

    public private(set) var words: [PhraseWord] = []
    /// Bumped on every reset. Retype completions run asynchronously; a completion whose
    /// captured generation no longer matches means a reset (click/Enter/focus change) raced
    /// it — the screen has moved on and the pending record/confirm must be dropped.
    public private(set) var generation = 0

    /// The language the phrase is locked to (first exactly-one-language word), nil if none yet.
    public var lockedLang: String? {
        for w in words { if case .locked(let lang) = w.kind { return lang } }
        return nil
    }

    /// A word that locked the phrase before the sibling-pair rule (a sibling pair, or a shared word
    /// long enough to settle it) still protects it. Without it, both damage counts of the Windows
    /// measurement moved in both directions (ukrainian-on-the-russian-layout, task 3.5).
    nonisolated(unsafe) public static var siblingPairsStillProtect = true

    /// The language a new word is judged against (the resolver's `phraseLang`). `lockedLang`, unless
    /// `siblingPairsStillProtect` is on: then the first word that locks, is a sibling pair, or is shared
    /// by both siblings, read as the language it was typed in, as it was before sibling pairs stopped
    /// locking. Only the judgement of the next word uses it; corrections and the ambiguity default
    /// still read `lockedLang`.
    public var guardLang: String? {
        guard Self.siblingPairsStillProtect else { return lockedLang }
        for w in words {
            switch w.kind {
            case .locked(let l): return l
            case .siblingPair(let typed, _): return typed
            case .shared(let l): return l
            default: continue
            }
        }
        return nil
    }

    public func reset() {
        if !words.isEmpty { CoreLog.write("phrase: reset (\(words.count) word(s))") }
        words = []
        generation &+= 1
    }

    /// Records an evaluated word. Pass `ifGeneration` from an async completion so a record
    /// that lost the race against a reset is dropped instead of corrupting the phrase.
    public func record(keys: [TypedKey], shownText: String, spacesAfter: Int,
                kind: WordKind, ifGeneration gen: Int? = nil, heldReads: Set<String>? = nil) {
        if let gen, gen != generation {
            CoreLog.write("phrase: record dropped (stale generation)")
            return
        }
        words.append(PhraseWord(keys: keys, shownText: shownText, spacesAfter: spacesAfter, kind: kind,
                                heldReads: heldReads))
    }

    /// An extra space arrived after the last recorded word (no new word between) — keeps the
    /// segment character math exact for multi-space runs.
    public func noteExtraSpace() {
        guard !words.isEmpty else { return }
        words[words.count - 1].spacesAfter += 1
    }

    /// A planned retro-correction: the on-screen segment to erase, its replacement, and the
    /// updated word records to store once the replacement succeeded.
    public struct Correction {
        public let oldSegment: String
        public let newSegment: String
        public let firstIndex: Int
        public let correctedWords: [PhraseWord]
    }

    /// Builds the correction toward `lang` (rendered through the layout `layoutID`): the
    /// segment from the first defaulted-to-another-language word through the last recorded
    /// word. Defaulted words, and unrecognised words inside the segment, re-render their keystrokes;
    /// neutral/locked words are reproduced verbatim. So is a rescued word whose re-rendering is not
    /// a word of `lang`; the segment starts at the first word that really changes.
    /// nil — nothing to re-render, the phrase is locked to a
    /// conflicting language, a re-render failed, or the segment exceeds the length cap.
    public func correction(toLang lang: String, layoutID: String, currentLocks: Bool = false) -> Correction? {
        if let locked = lockedLang, locked != lang {
            CoreLog.write("phrase: contradictory (locked \(locked), new \(lang)) — no correction")
            return nil
        }
        // Sibling pairs join a correction toward their other language only when the phrase reads as
        // that language alone (`currentLocks`: the word being converted is the evidence).
        let siblings = siblingEvidence(for: lang, currentLocks: currentLocks)

        // What each word becomes: its re-rendering, or nil to reproduce it as shown.
        var plan = [String?](repeating: nil, count: words.count)
        var first: Int?
        for (index, word) in words.enumerated() {
            let starts: Bool
            var isRescue = false
            switch word.kind {
            case .defaulted(let l): starts = l != lang
            case .rescued(let l):   starts = l != lang; isRescue = true
            case .siblingPair(_, let other): starts = siblings && other == lang
            default:                starts = false
            }
            // An unrecognised word never starts a correction; one that already spans it converts it.
            var joins = false
            if first != nil, case .unrecognised(let l) = word.kind { joins = l != lang }
            guard starts || joins else { continue }

            guard let rerendered = render(word.keys, layoutID) else {
                CoreLog.write("phrase: re-render failed — no correction")
                return nil
            }
            let shown = SoftGates.keepingRepair(rerendered, shown: word.shownText)
            if isRescue, !(isWord?(shown, lang) ?? false) {
                CoreLog.write("phrase: a rescued word stays, its other rendering is no word of \(lang)")
                continue
            }
            plan[index] = shown
            if first == nil { first = index }
        }
        first = takeLoneLetters(&plan, first: first, lang: lang, layoutID: layoutID)
        return assemble(plan, first: first, lang: lang)
    }

    /// Whether a word converted on the ambiguity preference takes the held words before it that
    /// read as the same language. A switch so the measurement can print both columns (the Windows
    /// `Held_words_follow_an_ambiguous_conversion`); rerun it before changing this.
    nonisolated(unsafe) public static var carriesHeldWordsWithAmbiguous = true

    /// The correction that goes with a word converted to `lang` on the ambiguity preference or the
    /// lock: `бути з тобою` typed on the English layout used to come out as `,enb p тобою` (field
    /// log, 11 December 2026), because only a single-winner word went back for the words before it.
    ///
    /// Narrower than `correction(toLang:)`, since a preference is weaker than a winner. Only held
    /// words are converted, and only those that read as `lang`; a held word that reads as something
    /// else is a barrier, and nothing before it is touched. Unrecognised words inside the span
    /// follow. Words an earlier preference already converted are left as they are: preference
    /// against preference is no evidence. Nothing is locked by this.
    public func heldCorrection(toLang lang: String, layoutID: String) -> Correction? {
        guard Self.carriesHeldWordsWithAmbiguous else { return nil }
        if let locked = lockedLang, locked != lang { return nil }

        var plan = [String?](repeating: nil, count: words.count)
        var first: Int?
        for (index, word) in words.enumerated() {
            if let reads = word.heldReads, !reads.contains(lang) {
                for i in 0...index { plan[i] = nil }
                first = nil
                continue
            }
            var joins = false
            if first != nil, case .unrecognised(let l) = word.kind { joins = l != lang }
            guard word.heldReads != nil || joins else { continue }

            guard let rerendered = render(word.keys, layoutID) else {
                CoreLog.write("phrase: re-render failed — no correction")
                return nil
            }
            let shown = SoftGates.keepingRepair(rerendered, shown: word.shownText)
            guard shown != word.shownText else { continue }
            plan[index] = shown
            if first == nil { first = index }
        }
        first = takeLoneLetters(&plan, first: first, lang: lang, layoutID: layoutID)
        return assemble(plan, first: first, lang: lang)
    }

    /// Whether a lone letter typed straight before a converting word follows it. A switch so the
    /// measurement can print both columns (the Windows `Lone_letters_follow_the_word_after_them`);
    /// rerun it before changing this.
    nonisolated(unsafe) public static var carriesLoneLetters = true

    /// `я з тобою` typed on the English layout came out as `z p тобою` (Windows, 17 December 2026).
    /// A single letter is never judged alone and is filed as unrecognised, and an unrecognised word
    /// joins a correction that already spans it but never starts one; here nothing before the
    /// letters started one.
    ///
    /// So the span is extended backwards over lone letters, from where it starts, or from the word
    /// being converted when there is no span. Each letter must be touching the span (the first word
    /// that is anything else ends the walk), must become a one-letter word of `lang`, and must not
    /// be a one-letter word where it was typed: `a` and `I` before an English word typed on a
    /// Cyrillic layout stay. The letters convert nothing on their own. They follow a conversion
    /// that is happening anyway, so they add no conversions, only letters to one. Without a word
    /// check nothing is taken.
    private func takeLoneLetters(_ plan: inout [String?], first: Int?, lang: String,
                                 layoutID: String) -> Int? {
        guard Self.carriesLoneLetters, let isWord else { return first }
        var first = first
        var index = (first ?? words.count) - 1
        while index >= 0 {
            let word = words[index]
            guard case .unrecognised(let typedLang) = word.kind, typedLang != lang,
                  SoftGates.letterCore(word.shownText).count == 1,
                  !isWord(word.shownText, typedLang),
                  let rerendered = render(word.keys, layoutID) else { break }
            let shown = SoftGates.keepingRepair(rerendered, shown: word.shownText)
            guard shown != word.shownText, isWord(shown, lang) else { break }
            plan[index] = shown
            first = index
            index -= 1
        }
        return first
    }

    /// Whether lone letters follow a conversion when the phrase is already locked to another
    /// language. A switch so the measurement can print both columns (the Windows
    /// `Lone_letters_follow_a_conversion_across_a_lock`); rerun it before changing this.
    nonisolated(unsafe) public static var loneLettersCrossALock = true

    /// The lone letters straight before the word being converted to `lang`, when the phrase is
    /// locked to another language: `test z p nj,j.` came out as `test z p тобою` (17 December 2026,
    /// the Mac app). `correction(toLang:)` and `heldCorrection(toLang:)` both return nothing against
    /// a lock, and the lone-letter step sat after that return, so an English word anywhere earlier
    /// in the phrase stopped it.
    ///
    /// The lock still stops everything it stopped before: held words and defaulted words are not
    /// touched. A lone letter is different. It is no word where it was typed, it is a word of
    /// `lang`, and it touches the word being converted, so it belongs to that word's layout
    /// mistake and not to the earlier part of the phrase. Same walk and same conditions as
    /// without a lock.
    ///
    /// nil unless the phrase is locked to another language; the two builders above already take
    /// lone letters otherwise. Only for a word that is being converted anyway: the held-run
    /// settlement must not call this, or letters alone would move the layout.
    public func loneLetterCorrection(toLang lang: String, layoutID: String) -> Correction? {
        guard Self.loneLettersCrossALock, let locked = lockedLang, locked != lang else { return nil }
        var plan = [String?](repeating: nil, count: words.count)
        let first = takeLoneLetters(&plan, first: nil, lang: lang, layoutID: layoutID)
        return assemble(plan, first: first, lang: lang)
    }

    /// The correction a kept word can start: every `siblingPair` that reads as `lang`, re-rendered
    /// through `layoutID`, from the first of them through the last recorded word. Only those words
    /// change; everything else in the segment is reproduced as shown. nil unless the phrase holds
    /// evidence for `lang` and none for its sibling (`siblingEvidence`), or when nothing changes, a
    /// re-render fails, or the segment exceeds the length cap. It does not look at `lockedLang`: a
    /// phrase opened by an English word says nothing about which of the two siblings it continues in.
    public func siblingCorrection(toLang lang: String, layoutID: String) -> Correction? {
        guard siblingEvidence(for: lang) else { return nil }
        var plan = [String?](repeating: nil, count: words.count)
        var first: Int?
        for (index, word) in words.enumerated() {
            guard case .siblingPair(_, let other) = word.kind, other == lang else { continue }
            guard let rerendered = render(word.keys, layoutID) else {
                CoreLog.write("phrase: re-render failed — no sibling correction")
                return nil
            }
            plan[index] = SoftGates.keepingRepair(rerendered, shown: word.shownText)
            if first == nil { first = index }
        }
        return assemble(plan, first: first, lang: lang)
    }

    private func assemble(_ plan: [String?], first: Int?, lang: String) -> Correction? {
        guard let first else { return nil }

        var old = "", new = ""
        var corrected: [PhraseWord] = []
        for index in first..<words.count {
            var word = words[index]
            let spaces = String(repeating: " ", count: word.spacesAfter)
            old += word.shownText + spaces
            if let shown = plan[index] {
                word.shownText = shown
                word.kind = .defaulted(lang: lang)
                word.heldReads = nil
            }
            new += word.shownText + spaces
            corrected.append(word)
        }
        guard old.count <= Self.maxCorrectionLength else {
            CoreLog.write("phrase: correction segment too long (\(old.count) chars) — skipped")
            return nil
        }
        return Correction(oldSegment: old, newSegment: new, firstIndex: first, correctedWords: corrected)
    }

    /// Commits a successful correction to the memory (call from the retype success completion,
    /// with the generation captured when the correction was planned).
    public func confirm(_ correction: Correction, ifGeneration gen: Int) {
        guard gen == generation else {
            CoreLog.write("phrase: confirm dropped (stale generation)")
            return
        }
        guard correction.firstIndex + correction.correctedWords.count == words.count else {
            reset()   // the phrase changed shape while the retype ran — memory is unreliable
            return
        }
        words.replaceSubrange(correction.firstIndex..., with: correction.correctedWords)
        CoreLog.write("phrase: correction committed (\(correction.correctedWords.count) word(s))")
    }
}
