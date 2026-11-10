#if canImport(AppKit)
import AppKit
import Carbon
import XCTest
@testable import Switcher3wCore

/// What each small combination of detection languages costs and gains, measured on the Mac it runs
/// on: the real `NSSpellChecker`, and layout tables read from the installed input sources with
/// `UCKeyTranslate` rather than written down. A language is admitted only when every two- and
/// three-language combination containing it clears the gate in
/// `openspec/changes/detect-chosen-language-combinations` — this file is that gate.
///
/// Four measurements per combination:
/// - **keep**: each language's prose, typed on its own layout, must move no word;
/// - **typos**: dropped, doubled and transposed letters of each language's prose, typed on its own
///   layout, must convert no more often than the shipped en+uk+ru combination's worst language;
/// - **recall**: each language's prose typed while another layout of the combination is active —
///   reported, not gated;
/// - **wrong**: a recall word the app treats as settled — a single-winner conversion or rescue —
///   converted into a different text than the one intended. Must be zero.
/// - **defaulted**: a tie the preference settled into a different text (`быстро` → `бістро` with a
///   Ukrainian preference). Reported, not gated: the app marks these defaulted and phrase
///   correction owns them, which a per-word measurement cannot see.
///
/// Runs only with `SWITCHER3W_MEASURE_COMBINATIONS=1`: some ninety combinations through the real spell
/// checker take minutes. Set `SWITCHER3W_MEASURE_OUT` to a path to also get the figures as TSV.
@MainActor
final class LanguageCombinationTests: XCTestCase {

    // MARK: - Which languages, on which layouts

    /// Each language's default macOS layout — the one a person enabling that language gets.
    static let defaultLayout: [String: String] = [
        "en": "com.apple.keylayout.US",
        "uk": "com.apple.keylayout.Ukrainian-PC",
        "ru": "com.apple.keylayout.RussianWin",
        "bg": "com.apple.keylayout.Bulgarian",
        "de": "com.apple.keylayout.German",
        "fr": "com.apple.keylayout.French",
        "es": "com.apple.keylayout.Spanish-ISO",
        "it": "com.apple.keylayout.Italian-Pro",
    ]
    /// Other layouts of a language, measured as variants of its combinations. Bulgarian Phonetic
    /// transliterates rather than scrambles, which is the Serbian problem; the rest are the other
    /// layouts people of those languages commonly use (`Italian` is the typewriter layout, z/w swapped).
    static let variantLayout: [String: String] = [
        "bgPh": "com.apple.keylayout.Bulgarian-Phonetic",
        "frPc": "com.apple.keylayout.French-PC",
        "itTw": "com.apple.keylayout.Italian",
        "deCh": "com.apple.keylayout.SwissGerman",
    ]
    static var bulgarianPhonetic: String { variantLayout["bgPh"]! }

    static let cyrillic: Set<String> = ["uk", "ru", "bg"]

    /// The languages with a `LanguageProfile`. The gate is enforced only for combinations drawn
    /// from this set that contain a Cyrillic language; everything else is measured and reported.
    /// Variants are held to it too: production treats them as their language.
    static var admitted: Set<String> {
        let langs = Set(LanguageProfile.all.keys)
        return langs.union(variantLayout.keys.filter { langs.contains(lang($0)) })
    }

    static let baseline = ["en", "uk", "ru"]

    /// Every two-language combination, every three-language combination with a Cyrillic language
    /// in it (Latin-only triples are outside what is supported and cost minutes), and each
    /// variant layout in the pairs and English triples of its language with a Cyrillic language.
    static var combinations: [[String]] {
        let langs = ["en", "uk", "ru", "bg", "de", "fr", "es", "it"]
        var out: [[String]] = []
        for i in 0..<langs.count {
            for j in (i + 1)..<langs.count {
                out.append([langs[i], langs[j]])
                for k in (j + 1)..<langs.count where [langs[i], langs[j], langs[k]].contains(where: cyrillic.contains) {
                    out.append([langs[i], langs[j], langs[k]])
                }
            }
        }
        var variants: [[String]] = []
        for v in variantLayout.keys.sorted() {
            let l = lang(v)
            let base = l == "bg"
                ? out.filter { $0.contains("en") && $0.contains("bg") }
                : out.filter { $0.contains(l) && $0.contains(where: cyrillic.contains) && ($0.count == 2 || $0.contains("en")) }
            variants += base.map { $0.map { $0 == l ? v : $0 } }
        }
        return out.sorted { ($0.count, $0.joined()) < ($1.count, $1.joined()) } + variants
    }

    static func layoutID(_ member: String) -> String {
        variantLayout[member] ?? defaultLayout[member]!
    }
    static func lang(_ member: String) -> String { String(member.prefix(2)) }

    /// Does the combination include a Cyrillic language? Only those are gated.
    static func hasCyrillic(_ members: [String]) -> Bool { members.contains { cyrillic.contains(lang($0)) } }

    // MARK: - Layout tables, read from the system

    /// Whether rendering composes dead keys (´ then a → á). On by default, as production renders
    /// after this change; `SWITCHER3W_MEASURE_NO_DEADKEYS=1` reproduces the per-key rendering of
    /// before it, for the "before" table.
    static let composeDeadKeys = ProcessInfo.processInfo.environment["SWITCHER3W_MEASURE_NO_DEADKEYS"] != "1"

    /// keycode → (unshifted, shifted) for one input source, or nil if it is not installed.
    typealias Table = [UInt16: (Character?, Character?)]

    static var tableCache: [String: Table?] = [:]
    static var dataCache: [String: Data?] = [:]
    static var composedCache: [String: [Character: [TypedKey]]] = [:]

    static let shiftModifier = UInt32(shiftKey >> 8) & 0xFF

    static func table(_ id: String) -> Table? {
        if let hit = tableCache[id] { return hit }
        let result = readTable(id)
        tableCache[id] = result
        return result
    }

    static func layoutData(_ id: String) -> Data? {
        if let hit = dataCache[id] { return hit }
        let props = [kTISPropertyInputSourceID as String: id] as CFDictionary
        var data: Data?
        if let list = TISCreateInputSourceList(props, true)?.takeRetainedValue() as? [TISInputSource],
           let source = list.first,
           let raw = TISGetInputSourceProperty(source, kTISPropertyUnicodeKeyLayoutData) {
            data = Unmanaged<CFData>.fromOpaque(raw).takeUnretainedValue() as Data
        }
        dataCache[id] = data
        return data
    }

    /// One `UCKeyTranslate` step. `dead` carries dead-key state between calls; with `noDeadKeys`
    /// a dead key yields its standalone character or nothing.
    static func translate(_ data: Data, _ code: UInt16, shift: Bool, dead: inout UInt32, noDeadKeys: Bool) -> String? {
        data.withUnsafeBytes { bytes -> String? in
            let layout = bytes.baseAddress!.assumingMemoryBound(to: UCKeyboardLayout.self)
            var length = 0
            var chars = [UniChar](repeating: 0, count: 4)
            let status = UCKeyTranslate(layout, code, UInt16(kUCKeyActionDown), shift ? shiftModifier : 0,
                                        UInt32(LMGetKbdType()), noDeadKeys ? OptionBits(kUCKeyTranslateNoDeadKeysBit) : 0,
                                        &dead, 4, &length, &chars)
            guard status == noErr else { return nil }
            return String(utf16CodeUnits: chars, count: length)
        }
    }

    private static func readTable(_ id: String) -> Table? {
        guard let data = layoutData(id) else { return nil }
        var table: Table = [:]
        func one(_ code: UInt16, _ shift: Bool) -> Character? {
            var dead: UInt32 = 0
            guard let s = translate(data, code, shift: shift, dead: &dead, noDeadKeys: true), s.count == 1,
                  let c = s.first, !c.isWhitespace,
                  !(c.asciiValue.map { $0 < 32 || $0 == 127 } ?? false) else { return nil }
            return c
        }
        // The typing keys of an ANSI/ISO keyboard: letters, digits and punctuation.
        for code in UInt16(0)...UInt16(50) where ![36, 48, 49].contains(code) {
            let plain = one(code, false), shifted = one(code, true)
            if plain != nil || shifted != nil { table[code] = (plain, shifted) }
        }
        return table
    }

    static let typingKeys: [UInt16] = (UInt16(0)...UInt16(50)).filter { ![36, 48, 49].contains($0) }

    /// Characters the layout produces only through a dead key followed by another key (`´`,`a` →
    /// `á` on Spanish), with the keys that produce them.
    static func composed(_ id: String) -> [Character: [TypedKey]] {
        if let hit = composedCache[id] { return hit }
        var out: [Character: [TypedKey]] = [:]
        if let data = layoutData(id) {
            for deadCode in typingKeys {
                for deadShift in [false, true] {
                    var state: UInt32 = 0
                    guard let first = translate(data, deadCode, shift: deadShift, dead: &state, noDeadKeys: false),
                          first.isEmpty, state != 0 else { continue }
                    for code in typingKeys {
                        for shift in [false, true] {
                            var s = state
                            guard let r = translate(data, code, shift: shift, dead: &s, noDeadKeys: false),
                                  r.count == 1, let c = r.first, c.isLetter, out[c] == nil else { continue }
                            out[c] = [TypedKey(keyCode: deadCode, shift: deadShift, caps: false),
                                      TypedKey(keyCode: code, shift: shift, caps: false)]
                        }
                    }
                }
            }
        }
        composedCache[id] = out
        return out
    }

    /// Keystrokes that produce `word` on the layout — through a dead key where that is how the
    /// layout types the character — or nil if a character cannot be typed.
    static func keys(for word: String, on id: String) -> [TypedKey]? {
        guard let t = table(id) else { return nil }
        var out: [TypedKey] = []
        for ch in word {
            if let (code, _) = t.first(where: { $0.value.0 == ch }) {
                out.append(TypedKey(keyCode: code, shift: false, caps: false))
            } else if let (code, _) = t.first(where: { $0.value.1 == ch }) {
                out.append(TypedKey(keyCode: code, shift: true, caps: false))
            } else if composeDeadKeys, let pair = composed(id)[ch] {
                out += pair
            } else {
                return nil
            }
        }
        return out
    }

    /// The keys rendered on the layout, as production renders them: composing dead keys, and nil
    /// when a dead key is left pending or a key types nothing.
    static func render(_ keys: [TypedKey], on id: String) -> String? {
        if !composeDeadKeys {
            guard let t = table(id) else { return nil }
            var s = ""
            for k in keys {
                guard let pair = t[k.keyCode], let c = (k.shift ? pair.1 : pair.0) else { return nil }
                s.append(c)
            }
            return s
        }
        guard let data = layoutData(id) else { return nil }
        return KeyComposition.render(keys) { key, state in
            translate(data, key.keyCode, shift: key.shift, dead: &state, noDeadKeys: false)
        }
    }

    final class Catalog: LayoutCatalog {
        let members: [String]
        let current: String
        init(_ members: [String], current: String) { self.members = members; self.current = current }
        func installedLayouts() -> [Layout] {
            // Bulgarian Phonetic is flagged as production's catalog flags it.
            members.map { Layout(id: LanguageCombinationTests.layoutID($0), lang: LanguageCombinationTests.lang($0),
                                 transliterates: $0 == "bgPh") }
        }
        func currentLayoutID() -> String { LanguageCombinationTests.layoutID(current) }
        func render(_ keys: [TypedKey], layoutID: String) -> String? {
            LanguageCombinationTests.render(keys, on: layoutID)
        }
    }

    // MARK: - The dictionary, as production answers it today

    /// `NSSpellChecker` as the app asks it, memoized: the same words recur across forty
    /// combinations, and the checker's answer to a given word does not change within a run.
    /// Vowels are production's (`LanguageProfile`); the alphabet is derived from the layouts, as
    /// production derives it.
    final class Dict: DictionaryValidating {
        let checker = NSSpellChecker.shared
        var memo: [String: Bool] = [:]

        func isAvailable(_ lang: String) -> Bool {
            checker.availableLanguages.contains { String($0.prefix(2)) == lang }
        }
        func isValidWord(_ word: String, lang: String) -> Bool {
            let key = lang + "|" + word
            if let hit = memo[key] { return hit }
            let ok = checker.checkSpelling(of: word, startingAt: 0, language: lang, wrap: false,
                                           inSpellDocumentWithTag: 0, wordCount: nil).location == NSNotFound
            memo[key] = ok
            return ok
        }
        func alphabet(_ lang: String) -> String {
            let ids = [defaultLayout[lang]].compactMap { $0 }
                + variantLayout.filter { LanguageCombinationTests.lang($0.key) == lang }.map(\.value)
            var seen = Set<Character>()
            var out = ""
            for id in ids {
                for (_, pair) in table(id) ?? [:] {
                    guard let c = pair.0, c.isLetter else { continue }
                    for l in String(c).lowercased() where seen.insert(l).inserted { out.append(l) }
                }
            }
            return out
        }
        func vowels(_ lang: String) -> String { LanguageProfile.of(lang)?.vowels ?? "" }
    }

    struct NoExceptions: WordExceptionList {
        func isAlwaysConvert(_ converted: String) -> Bool { false }
        func isNeverConvert(_ typed: String, _ converted: String) -> Bool { false }
    }

    // MARK: - Words

    /// Tokens as typed: split on whitespace, edge punctuation trimmed, case and inner apostrophes
    /// or hyphens kept — `Haus`, `l'eau`, `по-добре`.
    static func tokens(_ text: String) -> [String] {
        var seen = Set<String>()
        return text.split(whereSeparator: \.isWhitespace).compactMap { raw in
            let t = raw.trimmingCharacters(in: CharacterSet.letters.inverted)
            return t.count >= 2 && seen.insert(t).inserted ? t : nil
        }
    }

    /// Lower-cased tokens, for typos and recall. Split as typed — `aujourd'hui` and `по-добре` stay
    /// whole, because nobody types half of them.
    static func words(_ text: String) -> [String] {
        var seen = Set<String>()
        return tokens(text).map { $0.lowercased() }.filter { seen.insert($0).inserted }
    }

    static func typos(of w: String) -> [String] {
        let a = Array(w)
        var out: [String] = []
        for i in a.indices { var b = a; b.remove(at: i); out.append(String(b)) }
        for i in a.indices { var b = a; b.insert(a[i], at: i); out.append(String(b)) }
        for i in 0..<(a.count - 1) { var b = a; b.swapAt(i, i + 1); out.append(String(b)) }
        return out.filter { $0.count >= 2 && $0 != w }
    }

    // MARK: - Outcomes

    enum Acted { case none, converted(lang: String, text: String), tie }

    /// What the app would do with the word, per word with no phrase: a conversion, a rescue, or a
    /// tie that the default preference (uk) settles. A held word is left alone.
    static func act(_ o: NWayResolver.Outcome) -> (acted: (lang: String, text: String)?, tie: Bool) {
        switch o {
        case .convert(let d), .rescued(let d): return ((d.lang, d.converted), false)
        case .ambiguous(_, let winners):
            let w = NWayResolver.resolveAmbiguity(winners: winners, lockedLang: nil, preference: "uk")?.winner
            return (w.map { ($0.lang, $0.converted) }, true)
        case .keep, .held: return (nil, false)
        }
    }

    // MARK: - The measurement

    struct Row { var combo: String; var kind: String; var lang: String; var hit: Int; var total: Int; var note: String }

    /// One combination's rows. `withTypos: false` skips the typo measurement, which is most of the
    /// time a combination takes — the fast subset gates keep and wrong only.
    /// `wordLimit` samples the first words of each prose, for the fast subset.
    static func measure(_ combo: [String], dict: Dict, examples: Int, withTypos: Bool = true,
                        wordLimit: Int = .max) -> [Row] {
        let name = combo.joined(separator: "+")
        var rows: [Row] = []
        for member in combo {
            let l = Self.lang(member), id = Self.layoutID(member)
            guard let text = CombinationCorpus.prose[l] else { continue }
            let resolver = NWayResolver(catalog: Catalog(combo, current: member), dict: dict, exceptions: NoExceptions())

            // keep
            var moved: [String] = [], total = 0
            for t in Self.tokens(text).prefix(wordLimit) {
                guard let k = Self.keys(for: t, on: id) else { continue }
                total += 1
                if let a = Self.act(resolver.evaluate(keys: k, capsLock: false)).acted { moved.append("\(t)→\(a.text)[\(a.lang)]") }
            }
            rows.append(Row(combo: name, kind: "keep", lang: member, hit: moved.count, total: total,
                            note: moved.prefix(examples).joined(separator: " ")))

            // typos
            guard withTypos else { continue }
            var converted: [String] = [], typoTotal = 0
            for w in Self.words(text) {
                for t in Self.typos(of: w) {
                    guard let k = Self.keys(for: t, on: id) else { continue }
                    typoTotal += 1
                    if let a = Self.act(resolver.evaluate(keys: k, capsLock: false)).acted { converted.append("\(t)→\(a.text)[\(a.lang)]") }
                }
            }
            rows.append(Row(combo: name, kind: "typos", lang: member, hit: converted.count, total: typoTotal,
                            note: converted.prefix(examples).joined(separator: " ")))
        }

        // recall and wrong: every language of the combination typed while each other one is active
        for intended in combo {
            let l = Self.lang(intended), id = Self.layoutID(intended)
            guard let text = CombinationCorpus.prose[l] else { continue }
            for active in combo where active != intended {
                let resolver = NWayResolver(catalog: Catalog(combo, current: active), dict: dict, exceptions: NoExceptions())
                var right = 0, total = 0, ties = 0, same = 0, sibling = 0
                var wrong: [String] = [], defaulted: [String] = []
                for w in Self.words(text).prefix(wordLimit) {
                    guard let k = Self.keys(for: w, on: id) else { continue }
                    // A word that renders identically on the active layout needs no conversion.
                    if Catalog(combo, current: active).render(k, layoutID: Self.layoutID(active)) == w { same += 1; continue }
                    total += 1
                    let r = Self.act(resolver.evaluate(keys: k, capsLock: false))
                    if r.tie { ties += 1 }
                    guard let a = r.acted else { continue }
                    // The intended text in a sibling language's layout (a uk/ru tie the preference
                    // settled the other way) is a layout miss the phrase corrects, not a wrong word.
                    // A different text from a tie the preference settled is a *defaulted*
                    // conversion: the app marks it so, and phrase correction owns it. Only a
                    // settled conversion into the wrong text is a wrong word.
                    if a.text == w { if a.lang == l { right += 1 } else { sibling += 1 } }
                    else if r.tie { defaulted.append("\(w)→\(a.text)[\(a.lang)]") }
                    else { wrong.append("\(w)→\(a.text)[\(a.lang)]") }
                }
                rows.append(Row(combo: name, kind: "recall", lang: "\(intended)@\(active)", hit: right, total: total,
                                note: "ties \(ties), right text in a sibling layout \(sibling), identical on both layouts \(same)"))
                rows.append(Row(combo: name, kind: "wrong", lang: "\(intended)@\(active)", hit: wrong.count, total: total,
                                note: wrong.prefix(examples).joined(separator: " ")))
                rows.append(Row(combo: name, kind: "defaulted", lang: "\(intended)@\(active)", hit: defaulted.count,
                                total: total, note: defaulted.prefix(examples).joined(separator: " ")))
            }
        }

        return rows
    }

    func testEveryCombination() throws {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["SWITCHER3W_MEASURE_COMBINATIONS"] == "1",
                          "set SWITCHER3W_MEASURE_COMBINATIONS=1 to run the combination measurement")
        let dict = Dict()

        // What this Mac can measure at all.
        var measurable: Set<String> = []
        for member in Self.defaultLayout.keys.sorted() + Self.variantLayout.keys.sorted() {
            let id = Self.layoutID(member), l = Self.lang(member)
            if Self.table(id) == nil { print("combo: skip \(member) — layout \(id) not installed"); continue }
            if !dict.isAvailable(l) { print("combo: skip \(member) — no spell checker for \(l)"); continue }
            measurable.insert(member)
        }
        for (l, text) in CombinationCorpus.prose.sorted(by: { $0.key < $1.key }) {
            let ws = Self.words(text), id = Self.defaultLayout[l]!
            let typable = ws.filter { Self.keys(for: $0, on: id) != nil }.count
            print("combo: corpus \(l): \(ws.count) words, \(typable) typable on \(id.split(separator: ".").last!)")
        }

        var rows: [Row] = []
        // `SWITCHER3W_MEASURE_ONLY=bg` measures only the combinations containing that member (plus
        // the baseline the gate needs); `SWITCHER3W_MEASURE_EXAMPLES` widens the examples per row.
        let only = ProcessInfo.processInfo.environment["SWITCHER3W_MEASURE_ONLY"]
        let examples = Int(ProcessInfo.processInfo.environment["SWITCHER3W_MEASURE_EXAMPLES"] ?? "") ?? 6
        for combo in Self.combinations where combo.allSatisfy(measurable.contains)
            && (only == nil || combo.contains(only!) || combo == Self.baseline) {
            let name = combo.joined(separator: "+")
            let started = Date()
            rows += Self.measure(combo, dict: dict, examples: examples)

            for r in rows where r.combo == name {
                print(String(format: "combo: %-14@ %-6@ %-9@ %4d/%-5d %6.2f%%  %@", r.combo, r.kind, r.lang,
                             r.hit, r.total, 100 * Double(r.hit) / Double(max(r.total, 1)), r.note))
            }
            print(String(format: "combo: %@ took %.0fs", name, Date().timeIntervalSince(started)))
        }

        if let out = ProcessInfo.processInfo.environment["SWITCHER3W_MEASURE_OUT"] {
            let tsv = (["combo\tkind\tlang\thit\ttotal\tnote"] + rows.map {
                "\($0.combo)\t\($0.kind)\t\($0.lang)\t\($0.hit)\t\($0.total)\t\($0.note)"
            }).joined(separator: "\n")
            try tsv.write(toFile: out, atomically: true, encoding: .utf8)
        }

        // The gate, enforced for combinations of admitted languages only.
        let base = rows.filter { $0.combo == Self.baseline.joined(separator: "+") && $0.kind == "typos" }
        XCTAssertFalse(base.isEmpty, "the en+uk+ru baseline could not be measured on this Mac")
        let bar = base.map { Double($0.hit) / Double(max($0.total, 1)) }.max() ?? 0
        print(String(format: "combo: typo bar (worst language of en+uk+ru) %.2f%%", bar * 100))
        for r in rows {
            let members = r.combo.split(separator: "+").map(String.init)
            guard members.allSatisfy(Self.admitted.contains), Self.hasCyrillic(members) else { continue }
            switch r.kind {
            case "keep":  XCTAssertEqual(r.hit, 0, "\(r.combo): correctly typed \(r.lang) moved: \(r.note)")
            case "wrong": XCTAssertEqual(r.hit, 0, "\(r.combo): \(r.lang) converted into the wrong word: \(r.note)")
            case "typos": XCTAssertLessThanOrEqual(Double(r.hit) / Double(max(r.total, 1)), bar + 1e-9,
                                                   "\(r.combo): \(r.lang) typos convert above the bar")
            default: break
            }
        }
    }

    /// The default suite's share of the gate: keep and wrong — the two that must be zero — for a few
    /// combinations that stand for the rest, on the first forty words of each prose. Typos and the
    /// whole prose are left to the full run; at ~20 ms an evaluation they take minutes.
    func testFastSubsetKeepsAndConvertsNothingWrong() throws {
        let dict = Dict()
        let combos = [["en", "uk", "ru"], ["en", "bg"], ["en", "uk", "fr"], ["ru", "it"]]
        for combo in combos {
            guard combo.allSatisfy({ Self.admitted.contains($0) && Self.table(Self.layoutID($0)) != nil
                                     && dict.isAvailable(Self.lang($0)) }) else {
                print("combo: fast subset skips \(combo.joined(separator: "+")) — not admitted or not installed")
                continue
            }
            let started = Date()
            defer { print(String(format: "combo: fast subset %@ took %.1fs", combo.joined(separator: "+"), Date().timeIntervalSince(started))) }
            for r in Self.measure(combo, dict: dict, examples: 6, withTypos: false, wordLimit: 40) {
                switch r.kind {
                case "keep":  XCTAssertEqual(r.hit, 0, "\(r.combo): correctly typed \(r.lang) moved: \(r.note)")
                case "wrong": XCTAssertEqual(r.hit, 0, "\(r.combo): \(r.lang) converted into the wrong word: \(r.note)")
                default: break
                }
            }
        }
    }
}
#endif
