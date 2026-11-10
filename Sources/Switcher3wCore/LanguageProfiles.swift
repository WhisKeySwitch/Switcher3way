import Foundation

/// What the app knows about each language it detects, in one place.
///
/// The resolver works over whatever layouts the user has enabled, so a language needs no plumbing
/// to take part — but without its per-language knowledge it takes part on the dictionary alone:
/// no vowels means no gibberish rescue, no canary means a dictionary episode goes unnoticed, and no
/// short-word list (`ShortWords`) means every two-letter dictionary hit is believed. Every one of
/// those fails open, which was right for three languages and is the reason a profile is required
/// before a language is described as supported.
///
/// The short-word lists stay in `ShortWords.swift`, because the Windows `ShortWords.cs` is
/// generated from that file.
public struct LanguageProfile: Sendable {
    public enum Script: Sendable { case latin, cyrillic }

    /// 2-letter code, as `Layout.lang` spells it.
    public let code: String
    public let script: Script
    /// For `WordShape.isPlausible` and the transliteration check. Lower-case.
    public let vowels: String
    /// For `DictionarySentinel`: a common word the dictionary must accept, and mash it must reject.
    /// The word is chosen to belong to this language only among the languages of its script, so a
    /// dictionary answering for the wrong language fails it too. That ruled out the earlier `the`
    /// (German, French, Spanish and Italian all accept it) and `привет` (Bulgarian accepts it).
    public let canary: (word: String, mash: String)
    /// The language's name in itself, for Settings.
    public let nativeName: String
    /// Is `word` (lower-cased) a word of `lang`? The single place the resolver and the typo guard
    /// ask, so a language whose dictionary needs the question put differently has one hook.
    /// (German needed one — its nouns are only words capitalised — and was declined in
    /// `add-western-languages-with-cyrillic`; its handling is in that change's history.)
    @MainActor
    public static func isWord(_ word: String, lang: String, dict: DictionaryValidating) -> Bool {
        dict.isValidWord(word, lang: lang)
    }

    public static let all: [String: LanguageProfile] = [
        "en": .init(code: "en", script: .latin, vowels: "aeiouy",
                    canary: ("which", "zzqxjw"), nativeName: "English"),
        "uk": .init(code: "uk", script: .cyrillic, vowels: "аеєиіїоуюя",
                    canary: ("привіт", "нзукжз"), nativeName: "Українська"),
        "ru": .init(code: "ru", script: .cyrillic, vowels: "аеёиоуыэюя",
                    canary: ("спасибо", "нзукжз"), nativeName: "Русский"),
        // ъ is a full vowel in Bulgarian (`път`, `съм`, `къща`), not a sign as in Russian; without
        // it `път` reads as vowel-less. The canary avoids `привет`, which the Bulgarian dictionary
        // accepts.
        "bg": .init(code: "bg", script: .cyrillic, vowels: "аеиоуъюя",
                    canary: ("здравей", "нзукжз"), nativeName: "Български"),
        // The Western languages, each with its accented vowels — a word like `été` or `già` must
        // not read as vowel-less. Canaries checked against all eight dictionaries on macOS 27:
        // each is accepted by its own and rejected by every other (`bonjour` was not: English
        // accepts it). German and Spanish were measured and declined — each failed the typo bar in
        // a combination with Bulgarian — so they take part on the dictionary alone, as before.
        "fr": .init(code: "fr", script: .latin, vowels: "aeiouyàâéèêëîïôûùüÿœæ",
                    canary: ("pourquoi", "zzqxjw"), nativeName: "Français"),
        "it": .init(code: "it", script: .latin, vowels: "aeiouàèéìíòóù",
                    canary: ("grazie", "zzqxjw"), nativeName: "Italiano"),
    ]

    public static func of(_ lang: String) -> LanguageProfile? { all[String(lang.prefix(2))] }

    /// Do all these languages write in one script? A tie between them is a choice of language the
    /// preference setting can make; a tie across scripts is a coin toss between unrelated texts.
    public static func shareScript(_ langs: some Collection<String>) -> Bool {
        let scripts = langs.map { of($0)?.script }
        guard let first = scripts.first, let script = first else { return false }
        return scripts.allSatisfy { $0 == script }
    }
}
