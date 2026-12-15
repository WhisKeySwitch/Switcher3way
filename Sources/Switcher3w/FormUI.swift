import AppKit

/// Grouped-form primitives in the System Settings style (W1–W3):
/// a white rounded "box" with hairline separators between rows.
/// Used by the Settings tabs and the onboarding checklist.
@MainActor
final class FormBox: NSView {
    private let stack = NSStackView()

    // NSBox won't do: its contentView is positioned via autoresizing, and the box's
    // height isn't derived from the content constraints (rows collapse into a mess).
    // So we draw the background/border with a layer on a plain NSView, and the stack is
    // pinned to the edges — the box's height honestly equals the sum of the rows.
    init() {
        super.init(frame: .zero)
        wantsLayer = true
        translatesAutoresizingMaskIntoConstraints = false

        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 0
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)
        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: topAnchor),
            stack.bottomAnchor.constraint(equalTo: bottomAnchor),
            stack.leadingAnchor.constraint(equalTo: leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: trailingAnchor),
        ])
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    // Colors via updateLayer — repaints correctly when switching light/dark theme.
    override var wantsUpdateLayer: Bool { true }

    override func updateLayer() {
        layer?.cornerRadius = 8
        layer?.borderWidth = 1
        layer?.backgroundColor = NSColor.controlBackgroundColor.cgColor
        layer?.borderColor = NSColor.separatorColor.cgColor
    }

    /// Adds a row; before every row except the first — a hairline separator.
    func addRow(_ row: NSView) {
        if !stack.arrangedSubviews.isEmpty {
            let sep = NSBox()
            sep.boxType = .separator
            sep.translatesAutoresizingMaskIntoConstraints = false
            stack.addArrangedSubview(sep)
            sep.widthAnchor.constraint(equalTo: stack.widthAnchor).isActive = true
        }
        stack.addArrangedSubview(row)
        row.widthAnchor.constraint(equalTo: stack.widthAnchor).isActive = true
    }
}

/// The app's text sizes, as system text styles: the sizes are the system's, and named here once
/// so no view carries a point size of its own. On macOS today: body and headline 13 pt,
/// subheadline 11, footnote 10, title2 17. Whether a system setting resizes them is not known.
@MainActor
enum AppFont {
    static var body: NSFont { .preferredFont(forTextStyle: .body) }
    static var headline: NSFont { .preferredFont(forTextStyle: .headline) }
    static var callout: NSFont { .preferredFont(forTextStyle: .callout) }
    static var small: NSFont { .preferredFont(forTextStyle: .subheadline) }
    static var smallBold: NSFont { bold(.preferredFont(forTextStyle: .subheadline)) }
    static var caption: NSFont { .preferredFont(forTextStyle: .footnote) }
    static var captionBold: NSFont { bold(.preferredFont(forTextStyle: .footnote)) }
    static var title: NSFont { bold(.preferredFont(forTextStyle: .title2)) }
    /// The app's name on the About tab: title1, 22 pt today. It was a fixed 20 pt.
    static var appName: NSFont { bold(.preferredFont(forTextStyle: .title1)) }

    private static func bold(_ font: NSFont) -> NSFont {
        NSFontManager.shared.convert(font, toHaveTrait: .boldFontMask)
    }
}

/// A window that closes on Esc and on Cmd+W. The app is an accessory with no menu bar, so there
/// is no File > Close to carry Cmd+W and nothing maps Esc to cancel: each window answers the
/// keys itself. A field editor that wants Esc (the search field clearing itself) still gets it
/// first, because `cancelOperation` reaches the window only when nothing nearer took it.
final class KeyClosableWindow: NSWindow {
    override func cancelOperation(_ sender: Any?) {
        performClose(sender)
    }

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        // `characters`, not `charactersIgnoringModifiers`: with Cmd held the system reports the
        // Latin letter on a Cyrillic layout, and without it the same key is "ц" or "ш". For an
        // app whose users type Ukrainian and Russian, the other reading never matched.
        // Caps Lock and the numeric-pad and function flags are not part of the chord.
        let mods = event.modifierFlags.intersection([.command, .shift, .option, .control])
        if event.type == .keyDown, mods == .command, event.characters?.lowercased() == "w" {
            performClose(nil)
            return true
        }
        return super.performKeyEquivalent(with: event)
    }
}

/// Factories for common form elements (rows, section headers, footnotes, badges).
@MainActor
enum FormUI {
    /// Marks a row's title label, so a caller that must update it later finds it by what it is
    /// and not by how it looks. It used to be found by its font, which broke on any font change.
    static let rowTitleIdentifier = NSUserInterfaceItemIdentifier("FormUI.rowTitle")

    /// The title label of a row built by `row(...)`.
    static func titleLabel(in row: NSView) -> NSTextField? {
        if let tf = row as? NSTextField, tf.identifier == rowTitleIdentifier { return tf }
        for sub in row.subviews { if let hit = titleLabel(in: sub) { return hit } }
        return nil
    }

    /// Row "text on the left — control on the right". subtitle — a smaller gray second line (optional).
    static func row(title: String, subtitle: String? = nil, titleBold: Bool = false,
                    badge: String? = nil, control: NSView?) -> NSView {
        let row = NSView()
        row.translatesAutoresizingMaskIntoConstraints = false

        let titleLabel = NSTextField(labelWithString: title)
        titleLabel.font = titleBold ? AppFont.headline : AppFont.body
        titleLabel.identifier = rowTitleIdentifier
        titleLabel.lineBreakMode = .byTruncatingTail
        titleLabel.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)

        // Title (+ optional BETA badge) in a horizontal stack
        let titleStack = NSStackView()
        titleStack.orientation = .horizontal
        titleStack.spacing = 6
        titleStack.alignment = .centerY
        titleStack.addArrangedSubview(titleLabel)
        if let badge { titleStack.addArrangedSubview(betaBadge(badge)) }

        let textStack = NSStackView()
        textStack.orientation = .vertical
        textStack.alignment = .leading
        textStack.spacing = 2
        textStack.translatesAutoresizingMaskIntoConstraints = false
        textStack.addArrangedSubview(titleStack)
        if let subtitle {
            let sub = NSTextField(wrappingLabelWithString: subtitle)
            sub.font = AppFont.small
            sub.textColor = .secondaryLabelColor
            sub.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
            textStack.addArrangedSubview(sub)
        }
        row.addSubview(textStack)

        var constraints = [
            textStack.leadingAnchor.constraint(equalTo: row.leadingAnchor, constant: 12),
            textStack.topAnchor.constraint(equalTo: row.topAnchor, constant: 9),
            textStack.bottomAnchor.constraint(equalTo: row.bottomAnchor, constant: -9),
        ]
        if let control {
            // A switch or popup has no text of its own: without this VoiceOver reads "on, switch".
            if control is NSSwitch || control is NSPopUpButton {
                control.setAccessibilityLabel(title)
            }
            control.translatesAutoresizingMaskIntoConstraints = false
            control.setContentCompressionResistancePriority(.required, for: .horizontal)
            control.setContentHuggingPriority(.required, for: .horizontal)
            row.addSubview(control)
            constraints += [
                control.trailingAnchor.constraint(equalTo: row.trailingAnchor, constant: -12),
                control.centerYAnchor.constraint(equalTo: row.centerYAnchor),
                // A control taller than the text (popups) must not overflow the row
                control.topAnchor.constraint(greaterThanOrEqualTo: row.topAnchor, constant: 6),
                control.bottomAnchor.constraint(lessThanOrEqualTo: row.bottomAnchor, constant: -6),
                textStack.trailingAnchor.constraint(lessThanOrEqualTo: control.leadingAnchor, constant: -12),
            ]
        } else {
            constraints.append(textStack.trailingAnchor.constraint(lessThanOrEqualTo: row.trailingAnchor, constant: -12))
        }
        NSLayoutConstraint.activate(constraints)
        return row
    }

    /// Section header: uppercase in small bold gray, as in System Settings.
    static func sectionHeader(_ title: String) -> NSTextField {
        let label = NSTextField(labelWithString: title.uppercased())
        label.font = AppFont.smallBold
        label.textColor = .secondaryLabelColor
        return label
    }

    /// Footnote below a section — small gray, wrapping.
    static func footnote(_ text: String) -> NSTextField {
        let label = NSTextField(wrappingLabelWithString: text)
        label.font = AppFont.small
        label.textColor = .tertiaryLabelColor
        return label
    }

    /// A "pill" frame that repaints on theme change (for badges).
    private final class PillView: NSView {
        override var wantsUpdateLayer: Bool { true }
        override func updateLayer() {
            layer?.borderWidth = 1
            layer?.borderColor = NSColor.tertiaryLabelColor.cgColor
            layer?.cornerRadius = 7
        }
    }

    /// A "pill" badge (BETA / always off): frame, uppercase, small font.
    static func betaBadge(_ text: String) -> NSView {
        let label = NSTextField(labelWithString: text)
        label.font = AppFont.captionBold
        label.textColor = .secondaryLabelColor
        label.translatesAutoresizingMaskIntoConstraints = false
        let pill = PillView()
        pill.translatesAutoresizingMaskIntoConstraints = false
        pill.wantsLayer = true
        pill.addSubview(label)
        NSLayoutConstraint.activate([
            label.leadingAnchor.constraint(equalTo: pill.leadingAnchor, constant: 6),
            label.trailingAnchor.constraint(equalTo: pill.trailingAnchor, constant: -6),
            label.topAnchor.constraint(equalTo: pill.topAnchor, constant: 1),
            label.bottomAnchor.constraint(equalTo: pill.bottomAnchor, constant: -1),
        ])
        return pill
    }

    /// NSSwitch bound to an action; initial state — from isOn.
    static func makeSwitch(isOn: Bool, target: AnyObject?, action: Selector) -> NSSwitch {
        let sw = NSSwitch()
        sw.state = isOn ? .on : .off
        sw.target = target
        sw.action = action
        sw.controlSize = .small
        return sw
    }
}
