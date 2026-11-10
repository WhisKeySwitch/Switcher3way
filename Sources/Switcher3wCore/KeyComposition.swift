import Foundation

/// How a run of keystrokes becomes the text the user saw, dead keys included.
///
/// A dead key types nothing by itself and changes what the next key types: `´` then `a` is `á` on
/// the Spanish layout, `^` then `e` is `ê` on French. Rendering one key at a time cannot express
/// that, and it left every word with a dead-key accent unreadable in its own layout — `está` never
/// reached the dictionary as a word. The platform supplies the translation of one key with the
/// state carried in and out (`UCKeyTranslate` on macOS); the rules about what counts as a rendering
/// live here, so they are the same for the app and for its tests.
public enum KeyComposition {

    /// One key's translation: the characters it produced (possibly none) and the dead-key state it
    /// leaves. Nil when the platform could not translate the key at all.
    public typealias Translate = (_ key: TypedKey, _ deadState: inout UInt32) -> String?

    /// The keys as text, or nil when that text would not be what the user saw: a key that types
    /// nothing and is not a dead key, a dead key still pending at the end of the word, or a control
    /// character.
    public static func render(_ keys: [TypedKey], translate: Translate) -> String? {
        // "Pending" is whether the last key typed nothing while leaving state behind — not whether
        // the state is zero: `UCKeyTranslate` leaves bits set after it has composed (`á` on
        // Spanish-ISO returns state 131072), so a zero test called every accented word unfinished.
        var state: UInt32 = 0
        var pending = false
        var out = ""
        for key in keys {
            guard let typed = translate(key, &state) else { return nil }
            if typed.isEmpty {
                guard state != 0 else { return nil }   // types nothing, and is not waiting for a key
                pending = true                          // a dead key, waiting for the next one
                continue
            }
            pending = false
            guard !typed.unicodeScalars.contains(where: { $0.value < 32 || $0.value == 127 }) else { return nil }
            out += typed
        }
        return pending ? nil : out
    }

    /// How many characters each key leaves on screen once composed: a dead key and the key it
    /// combines with are one character between them. Used to erase exactly the word on screen, and
    /// to drop a whole composed character on Backspace. Nil under the same conditions as `render`.
    ///
    /// `screenLength` is the number of `Character`s, which is what one Backspace removes.
    public static func screenLength(_ keys: [TypedKey], translate: Translate) -> Int? {
        render(keys, translate: translate)?.count
    }

    /// The buffered keys after one Backspace: as many keys as the character Backspace removed was
    /// made of — two for a dead-key accent, one otherwise. `length` is the screen length of a run of
    /// keys in the current layout; when it cannot answer (a dead key pending, a layout with no data),
    /// one key goes, as it always did.
    public static func afterBackspace(_ keys: [TypedKey], length: ([TypedKey]) -> Int?) -> [TypedKey] {
        guard !keys.isEmpty else { return [] }
        guard let shown = length(keys), shown > 0 else { return Array(keys.dropLast()) }
        var rest = Array(keys.dropLast())
        // Drop keys until the screen holds one character fewer. A pending dead key in the middle
        // renders as nil, so keep dropping through it.
        while !rest.isEmpty, (length(rest) ?? shown) >= shown {
            rest.removeLast()
        }
        return rest
    }
}
