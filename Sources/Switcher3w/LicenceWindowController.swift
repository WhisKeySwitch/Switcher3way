#if SWITCHER_TRIAL
import AppKit
import Switcher3wLicence

/// The window a licence key is entered in. A key is 200-odd characters and arrives by email or from
/// the purchase page, so the field wraps, takes a paste, and is forgiving about spaces and line
/// breaks (`LicenceKey.normalise`); a refusal says what to do about it.
@MainActor
final class LicenceWindowController: NSObject, NSTextViewDelegate {
    private var window: NSWindow?
    private var field: NSTextView?
    private var message: NSTextField?
    private var activate: NSButton?

    func show() {
        if window == nil { build() }
        field?.string = ""
        showMessage(TrustedLicenceKeys.trustsSandbox ? "Test build: Paddle sandbox keys are accepted." : "", isError: false)
        updateButton()
        // An agent app is not in front until it asks to be; without this the window opens behind
        // whatever the user was typing in.
        NSApp.activate(ignoringOtherApps: true)
        window?.center()
        window?.makeKeyAndOrderFront(nil)
        window?.makeFirstResponder(field)
    }

    private func build() {
        let w = KeyClosableWindow(contentRect: NSRect(x: 0, y: 0, width: 480, height: 300),
                                  styleMask: [.titled, .closable], backing: .buffered, defer: false)
        w.title = "Enter Licence Key"
        w.isReleasedWhenClosed = false

        let stack = NSStackView()
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 12
        stack.edgeInsets = NSEdgeInsets(top: 22, left: 24, bottom: 20, right: 24)
        stack.translatesAutoresizingMaskIntoConstraints = false

        let heading = NSTextField(labelWithString: "Enter your Switcher3Way licence key")
        heading.font = AppFont.headline
        stack.addArrangedSubview(heading)

        let hint = NSTextField(wrappingLabelWithString:
            "It is in the email you received after buying, and starts with S3W1-. Paste the whole key.")
        hint.font = AppFont.callout
        hint.textColor = .secondaryLabelColor
        hint.preferredMaxLayoutWidth = 432
        stack.addArrangedSubview(hint)

        let scroll = NSTextView.scrollableTextView()
        scroll.borderType = .bezelBorder
        scroll.hasVerticalScroller = false
        let text = scroll.documentView as! NSTextView
        text.font = NSFont.monospacedSystemFont(ofSize: NSFont.smallSystemFontSize, weight: .regular)
        text.isRichText = false
        text.isAutomaticQuoteSubstitutionEnabled = false
        text.isAutomaticDashSubstitutionEnabled = false
        text.isAutomaticTextReplacementEnabled = false
        text.isAutomaticSpellingCorrectionEnabled = false
        text.isContinuousSpellCheckingEnabled = false
        text.delegate = self
        text.setAccessibilityLabel("Licence key")
        scroll.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            scroll.widthAnchor.constraint(equalToConstant: 432),
            scroll.heightAnchor.constraint(equalToConstant: 76),
        ])
        stack.addArrangedSubview(scroll)
        field = text

        let msg = NSTextField(wrappingLabelWithString: "")
        msg.font = AppFont.callout
        msg.preferredMaxLayoutWidth = 432
        stack.addArrangedSubview(msg)
        message = msg

        let buttons = NSStackView()
        buttons.orientation = .horizontal
        buttons.spacing = 8
        let buy = NSButton(title: "Buy a Licence…", target: self, action: #selector(buyTapped))
        buy.bezelStyle = .rounded
        let spacer = NSView()
        spacer.setContentHuggingPriority(.defaultLow, for: .horizontal)
        let cancel = NSButton(title: "Cancel", target: self, action: #selector(cancelTapped))
        cancel.bezelStyle = .rounded
        let ok = NSButton(title: "Activate", target: self, action: #selector(activateTapped))
        ok.bezelStyle = .rounded
        ok.keyEquivalent = "\r"
        buttons.addArrangedSubview(buy)
        buttons.addArrangedSubview(spacer)
        buttons.addArrangedSubview(cancel)
        buttons.addArrangedSubview(ok)
        buttons.translatesAutoresizingMaskIntoConstraints = false
        buttons.widthAnchor.constraint(equalToConstant: 432).isActive = true
        stack.addArrangedSubview(buttons)
        activate = ok

        w.contentView?.addSubview(stack)
        if let cv = w.contentView {
            NSLayoutConstraint.activate([
                stack.topAnchor.constraint(equalTo: cv.topAnchor),
                stack.leadingAnchor.constraint(equalTo: cv.leadingAnchor),
                stack.trailingAnchor.constraint(equalTo: cv.trailingAnchor),
                stack.bottomAnchor.constraint(equalTo: cv.bottomAnchor),
            ])
        }
        window = w
    }

    func textDidChange(_ notification: Notification) {
        updateButton()
        showMessage("", isError: false)
    }

    /// Return activates; a key has no line breaks of its own to type.
    func textView(_ textView: NSTextView, doCommandBy selector: Selector) -> Bool {
        guard selector == #selector(NSResponder.insertNewline(_:)) else { return false }
        if activate?.isEnabled == true { activateTapped() }
        return true
    }

    private func updateButton() {
        activate?.isEnabled = !LicenceKey.normalise(field?.string ?? "").isEmpty
    }

    private func showMessage(_ text: String, isError: Bool) {
        message?.stringValue = text
        message?.textColor = isError ? .systemRed : .secondaryLabelColor
    }

    @objc private func activateTapped() {
        switch Purchases.shared.enterLicence(field?.string ?? "") {
        case .success(let licence):
            showMessage("Thank you. Switcher3Way is licensed\(licence.email.map { " to \($0)" } ?? "").", isError: false)
            activate?.isEnabled = false
            // Long enough to read the confirmation; the menu already says it too.
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { [weak self] in self?.window?.close() }
        case .failure(let reason):
            showMessage(Self.explain(reason), isError: true)
        }
    }

    static func explain(_ reason: LicenceKeyFailure) -> String {
        switch reason {
        case .notAKey:
            return "That doesn't look like a Switcher3Way licence key. It starts with S3W1-."
        case .invalidSignature:
            return "This key is not valid. Check that it was copied whole, from S3W1- to the last character."
        case .wrongProduct:
            return "This is a licence for another app, not Switcher3Way."
        case .unsupportedVersion:
            return "This key needs a newer version of Switcher3Way."
        }
    }

    @objc private func buyTapped() {
        Purchases.shared.openBuyPage()
    }

    @objc private func cancelTapped() {
        window?.close()
    }
}
#endif  // SWITCHER_TRIAL
