import AppKit
import ApplicationServices

/// Onboarding checklist (W3): a single persistent window instead of a chain of modal alerts.
/// Live permission status (polled once a second), a one-line "why" explanation,
/// an inline launch-at-login switch. Closing loses nothing — the window can be reopened.
@MainActor
final class OnboardingWindowController: NSObject, NSWindowDelegate {
    private var window: NSWindow?
    private var pollTimer: Timer?
    /// The window is being shown because permissions the app once had now read as missing.
    private var showLostNotice = false

    // Live elements of the checklist rows
    private var accBubble: NSView?
    private var accTrailing: NSStackView?
    private var inpBubble: NSView?
    private var inpTrailing: NSStackView?
    private var stepLabel: NSTextField?

    /// All permissions granted (on Continue) — AppDelegate starts monitoring.
    var onAllGranted: (() -> Void)?
    /// Input Monitoring was just granted — a restart is needed (as in the old wizard).
    var onRequestRestart: (() -> Void)?
    /// The user pressed Reset Permissions — AppDelegate clears the app's TCC entries.
    var onRequestReset: (() -> Void)?
    /// Whether the keyboard monitor is actually running. The permission readings alone are not
    /// evidence of that (see `AppDelegate.startMonitoring`), and this window must not say
    /// "working" on their word.
    var monitoringIsRunning: (() -> Bool)?
    private var noticeLabel: NSTextField?
    private var lastDone: Bool?
    private var hintLabel: NSTextField?
    private var resetButton: NSButton?

    private var accGranted: Bool { Permissions.accessibility }
    private var inpGranted: Bool { Permissions.inputMonitoring }
    /// The Store build asks for one permission, so its checklist has one row.
    private var steps: Int { Permissions.asksForInputMonitoring ? 2 : 1 }

    func show(lostNotice: Bool = false) {
        // The notice and its Reset button are part of the layout, so a window built without them
        // is rebuilt when they are wanted. Asking again without the notice keeps the one on screen.
        if lostNotice && !showLostNotice {
            showLostNotice = true
            window?.close()
            window = nil
        }
        // Onboarding replaces the old one-time launch-at-login alert — clear its flag.
        SettingsManager.shared.launchAtLoginAsked = true

        // A new window starts with its hint showing and its own size, whatever the last one
        // was told: forget that, or a rebuild that finds the same state skips its first layout.
        if window == nil { window = buildWindow(); lastDone = nil }
        refresh()
        window?.center()
        window?.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
        startPolling()
    }

    // MARK: - Window construction

    private func buildWindow() -> NSWindow {
        let icon = NSImageView(image: NSApp.applicationIconImage ?? NSImage())
        icon.translatesAutoresizingMaskIntoConstraints = false
        icon.widthAnchor.constraint(equalToConstant: 56).isActive = true
        icon.heightAnchor.constraint(equalToConstant: 56).isActive = true

        let title = NSTextField(labelWithString: L10n.onboardingTitle)
        title.font = AppFont.title
        title.alignment = .center

        let subtitle = NSTextField(wrappingLabelWithString: Permissions.asksForInputMonitoring
                                   ? L10n.onboardingSubtitle : L10n.onboardingSubtitleOne)
        subtitle.font = AppFont.callout
        subtitle.textColor = .secondaryLabelColor
        subtitle.alignment = .center

        var headerViews: [NSView] = [icon, title, subtitle]

        if showLostNotice {
            let notice = NSTextField(wrappingLabelWithString: L10n.onboardingResetNotice)
            notice.font = AppFont.small
            notice.textColor = .systemOrange
            notice.alignment = .center
            notice.preferredMaxLayoutWidth = 400
            noticeLabel = notice
            headerViews.append(notice)
        }

        // Checklist: two permissions + launch at login (instead of a separate alert)
        let box = FormBox()

        // Title: the list's name as the user will find it — renamed in macOS 27.0 and again in 27.3.
        let pane = Permissions.accessibilityPane
        let accTitle: String
        switch pane {
        case .accessibility: accTitle = L10n.onboardingAccessibilityTitle
        case .deviceControl: accTitle = L10n.onboardingAccessibilityTitle27
        case .protectionOverride: accTitle = L10n.onboardingAccessibilityTitle273
        }
        let (accRow, accB, accT) = makeChecklistRow(
            number: 1,
            title: accTitle,
            subtitle: Permissions.asksForInputMonitoring
                ? L10n.onboardingAccessibilityText : L10n.onboardingOnePermissionText,
            action: #selector(openAccessibilitySettings))
        accBubble = accB; accTrailing = accT
        box.addRow(accRow)

        if Permissions.asksForInputMonitoring {
            let (inpRow, inpB, inpT) = makeChecklistRow(
                number: 2,
                title: L10n.onboardingInputMonitoringTitle,
                subtitle: L10n.onboardingInputMonitoringText,
                action: #selector(openInputMonitoringSettings))
            inpBubble = inpB; inpTrailing = inpT
            box.addRow(inpRow)
        }

        let loginSwitch = FormUI.makeSwitch(isOn: SettingsManager.shared.launchAtLogin,
                                            target: self, action: #selector(launchAtLoginChanged))
        box.addRow(FormUI.row(title: L10n.settingsLaunchAtLogin, control: loginSwitch))

        // Footer: step on the left, Continue on the right
        // The status line wraps and has its own row: with a third button beside it, the
        // all-granted sentence was cut off and the buttons were squeezed to nothing.
        let step = NSTextField(wrappingLabelWithString: "")
        step.font = AppFont.small
        step.textColor = .tertiaryLabelColor
        step.preferredMaxLayoutWidth = 400
        stepLabel = step

        let continueBtn = NSButton(title: L10n.onboardingContinue, target: self, action: #selector(continueTapped))
        continueBtn.bezelStyle = .rounded
        continueBtn.keyEquivalent = "\r"

        // Reset sits beside the step label and only with the notice: it is the answer to "System
        // Settings shows the switch on and the app still says missing", and nothing else.
        var footerViews: [NSView] = []
        if showLostNotice {
            let resetBtn = NSButton(title: L10n.onboardingReset, target: self, action: #selector(resetTapped))
            resetBtn.bezelStyle = .rounded
            resetButton = resetBtn
            footerViews.append(resetBtn)
        }
        footerViews += [NSView(), continueBtn]
        let footer = NSStackView(views: footerViews)
        footer.orientation = .horizontal
        footer.translatesAutoresizingMaskIntoConstraints = false

        // macOS 27.3 offers two buttons when the app is added and makes the one that does not
        // work for this app the default. Say which to press, by Apple's names for both, and what
        // the dialog after it asks. `refresh` swaps this for the Choose Apps diagnosis.
        var belowBox: [NSView] = []
        if pane == .protectionOverride {
            let hint = FormUI.footnote(L10n.onboardingAccessibilityHint273)
            hint.alignment = .left
            hint.preferredMaxLayoutWidth = 400
            hintLabel = hint
            belowBox.append(hint)
        }

        let stack = NSStackView(views: headerViews + [box] + belowBox + [step, footer])
        stack.orientation = .vertical
        stack.alignment = .centerX
        stack.spacing = 10
        stack.setCustomSpacing(16, after: subtitle)
        stack.setCustomSpacing(belowBox.isEmpty ? 14 : 8, after: box)
        if let hint = belowBox.last { stack.setCustomSpacing(14, after: hint) }
        stack.setCustomSpacing(12, after: step)
        stack.translatesAutoresizingMaskIntoConstraints = false

        let content = NSView()
        content.translatesAutoresizingMaskIntoConstraints = false
        content.addSubview(stack)
        NSLayoutConstraint.activate([
            content.widthAnchor.constraint(equalToConstant: 460),
            step.widthAnchor.constraint(equalTo: stack.widthAnchor, constant: -8),
            stack.topAnchor.constraint(equalTo: content.topAnchor, constant: 18),
            stack.bottomAnchor.constraint(equalTo: content.bottomAnchor, constant: -20),
            stack.leadingAnchor.constraint(equalTo: content.leadingAnchor, constant: 24),
            stack.trailingAnchor.constraint(equalTo: content.trailingAnchor, constant: -24),
            box.widthAnchor.constraint(equalTo: stack.widthAnchor),
            footer.widthAnchor.constraint(equalTo: stack.widthAnchor),
        ] + belowBox.map { $0.widthAnchor.constraint(equalTo: stack.widthAnchor, constant: -8) })

        let vc = NSViewController()
        vc.view = content
        let win = KeyClosableWindow(contentViewController: vc)   // closes on Esc and Cmd+W
        win.styleMask = [.titled, .closable]
        win.title = L10n.onboardingTitle
        win.isReleasedWhenClosed = false
        win.level = .floating
        win.delegate = self
        return win
    }

    /// Width left for a row's text: the 460-point window less its margins, the row's insets, the
    /// number bubble and the widest trailing control (the "Open Settings" button).
    private static let rowTextWidth: CGFloat = 240

    /// Checklist row: number bubble, title + explanation, status/button on the right.
    private func makeChecklistRow(number: Int, title: String, subtitle: String,
                                  action: Selector) -> (NSView, NSView, NSStackView) {
        let bubble = NSView()
        bubble.translatesAutoresizingMaskIntoConstraints = false
        bubble.wantsLayer = true
        bubble.layer?.cornerRadius = 10
        bubble.widthAnchor.constraint(equalToConstant: 20).isActive = true
        bubble.heightAnchor.constraint(equalToConstant: 20).isActive = true
        let bubbleLabel = NSTextField(labelWithString: "\(number)")
        bubbleLabel.font = AppFont.smallBold
        bubbleLabel.alignment = .center
        bubbleLabel.translatesAutoresizingMaskIntoConstraints = false
        bubble.addSubview(bubbleLabel)
        NSLayoutConstraint.activate([
            bubbleLabel.centerXAnchor.constraint(equalTo: bubble.centerXAnchor),
            bubbleLabel.centerYAnchor.constraint(equalTo: bubble.centerYAnchor),
        ])

        // Both labels wrap at a stated width. Without one, a wrapping label reports the height
        // of a single line while it is drawn on two, and the row below is laid over it: seen
        // with "System & App Protection Override", whose row ran into "Input Monitoring". The
        // list's name is longer still in German and Greek, so the title wraps too.
        let titleLabel = NSTextField(wrappingLabelWithString: title)
        titleLabel.font = AppFont.headline
        titleLabel.textColor = .labelColor
        titleLabel.preferredMaxLayoutWidth = Self.rowTextWidth
        let subLabel = NSTextField(wrappingLabelWithString: subtitle)
        subLabel.font = AppFont.small
        subLabel.textColor = .secondaryLabelColor
        subLabel.preferredMaxLayoutWidth = Self.rowTextWidth
        let textStack = NSStackView(views: [titleLabel, subLabel])
        textStack.orientation = .vertical
        textStack.alignment = .leading
        textStack.spacing = 2

        // The right side changes on poll: an "Open Settings" button ↔ a "Granted" label
        let trailing = NSStackView()
        trailing.orientation = .horizontal
        let button = NSButton(title: L10n.wizardOpenSettings, target: self, action: action)
        button.bezelStyle = .rounded
        button.controlSize = .small
        trailing.addArrangedSubview(button)

        let row = NSStackView(views: [bubble, textStack, NSView(), trailing])
        row.orientation = .horizontal
        row.alignment = .centerY
        row.spacing = 10
        row.edgeInsets = NSEdgeInsets(top: 10, left: 12, bottom: 10, right: 12)
        row.translatesAutoresizingMaskIntoConstraints = false
        // Stated outright: with centre alignment the stack let three lines of text run to the
        // row's edges, so the title sat on the separator above it.
        NSLayoutConstraint.activate([
            textStack.topAnchor.constraint(greaterThanOrEqualTo: row.topAnchor, constant: 10),
            textStack.bottomAnchor.constraint(lessThanOrEqualTo: row.bottomAnchor, constant: -10),
        ])
        return (row, bubble, trailing)
    }

    // MARK: - Live status

    private func startPolling() {
        pollTimer?.invalidate()
        pollTimer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.poll() }
        }
    }

    private func poll() {
        let inpWasGranted = inpTrailingShowsGranted
        refresh()
        // Input Monitoring was just granted: like the old wizard — restart,
        // otherwise the event tap won't work (a macOS requirement). Not in the Store build, which
        // never asks for it: the grant watcher starts monitoring there without a relaunch.
        if Permissions.asksForInputMonitoring && inpGranted && !inpWasGranted && accGranted {
            rslog("Input Monitoring granted! Restarting...")
            SettingsManager.shared.permissionsWereGranted = true
            pollTimer?.invalidate()
            pollTimer = nil
            onRequestRestart?()
        }
    }

    private var inpTrailingShowsGranted = false
    private var lastLimited = false

    /// Redraws the rows to match the current permission state.
    private func refresh() {
        updateRow(bubble: accBubble, trailing: accTrailing, granted: accGranted,
                  number: 1, action: #selector(openAccessibilitySettings))
        updateRow(bubble: inpBubble, trailing: inpTrailing, granted: inpGranted,
                  number: 2, action: #selector(openInputMonitoringSettings))
        inpTrailingShowsGranted = inpGranted

        let total = steps
        let granted = (accGranted ? 1 : 0) + (Permissions.asksForInputMonitoring && inpGranted ? 1 : 0)
        // "Working" is said only when the monitor runs. Granted-but-not-running is its own
        // state and gets its own sentence; the notice and Reset stay for it.
        // Added with Choose Apps: the row stays ungranted, and the hint becomes the reason.
        let limited = Permissions.accessibilityIsLimited
        hintLabel?.stringValue = limited ? L10n.onboardingAccessibilityLimited : L10n.onboardingAccessibilityHint273
        hintLabel?.textColor = limited ? .systemOrange : .tertiaryLabelColor
        if limited != lastLimited {
            lastLimited = limited
            rslog("Onboarding: accessibility \(limited ? "is limited to chosen apps — saying so" : "is no longer limited")")
        }

        let running = monitoringIsRunning?() ?? true
        noticeLabel?.isHidden = granted == total && running
        resetButton?.isHidden = granted == total && running
        // Nothing left to press: the hint goes too, and the window closes up around what is
        // left. Otherwise the rows stretch to fill the space (seen: a double-height last row).
        let done = granted == total && running
        // Compared on `lastDone` alone: before 27.3 there is no hint label, and a comparison
        // with it was true on every poll, so the window was resized once a second.
        if lastDone != done {
            hintLabel?.isHidden = done
            lastDone = done
            if let win = window, let view = win.contentView {
                view.layoutSubtreeIfNeeded()
                win.setContentSize(view.fittingSize)
            }
        }
        if granted == total && !running {
            stepLabel?.stringValue = L10n.onboardingGrantedNotRunning
        } else if granted == total {
            stepLabel?.stringValue = L10n.permissionsOkText
            SettingsManager.shared.permissionsWereGranted = true
        } else {
            // The step named is the first row still open, not a count of the granted ones:
            // with only the first row missing this read "Step 2 of 2".
            let open = !accGranted ? 1 : min(2, total)
            stepLabel?.stringValue = L10n.onboardingStep(open, total)
        }
    }

    private func updateRow(bubble: NSView?, trailing: NSStackView?, granted: Bool,
                           number: Int, action: Selector) {
        guard let bubble, let trailing else { return }
        if let label = bubble.subviews.first as? NSTextField {
            label.stringValue = granted ? "✓" : "\(number)"
            // The tick sits on the accent fill, so it takes the colour the system pairs with
            // that fill rather than a fixed white.
            label.textColor = granted ? .alternateSelectedControlTextColor : .secondaryLabelColor
        }
        bubble.layer?.backgroundColor = granted ? NSColor.controlAccentColor.cgColor : nil
        bubble.layer?.borderWidth = granted ? 0 : 1.5
        bubble.layer?.borderColor = NSColor.tertiaryLabelColor.cgColor

        let showsGranted = trailing.arrangedSubviews.first is NSTextField
        guard showsGranted != granted else { return }
        trailing.arrangedSubviews.forEach { $0.removeFromSuperview() }
        if granted {
            let label = NSTextField(labelWithString: L10n.onboardingGranted)
            label.font = AppFont.smallBold
            label.textColor = .controlAccentColor
            trailing.addArrangedSubview(label)
        } else {
            let button = NSButton(title: L10n.wizardOpenSettings, target: self, action: action)
            button.bezelStyle = .rounded
            button.controlSize = .small
            trailing.addArrangedSubview(button)
        }
    }

    // MARK: - Actions

    @objc private func openAccessibilitySettings() {
        // System dialog: prompt=true adds the app to the Accessibility list automatically.
        let options = ["AXTrustedCheckOptionPrompt" as CFString: true as CFBoolean] as CFDictionary
        _ = AXIsProcessTrustedWithOptions(options)

        // On macOS 27.3 the list this opens is System & App Protection Override: the anchor kept
        // its name (it is still in that version's SecurityPrivacyExtension) while the list's
        // title changed. `Privacy_AccessibilityApps` is the other, designation-only list.
        //
        // ...except that dialog no longer appears on macOS 27 — observed here with this app both
        // sandboxed and not, and reported for other apps (Clipy, Shottr) on the same machine, so
        // it is the system that changed rather than anything about this build. The button sat
        // there doing nothing at all: no dialog, and nothing logged by tccd. Meanwhile the Input
        // Monitoring request beside it still works, which is what made it look app-specific.
        //
        // A control that silently does nothing is worse than no control, so open the pane as well
        // and let the user add the app by hand. Harmless where the prompt does still appear.
        //
        // System Settings will not navigate to the anchor if it is already running — a macOS
        // quirk we cannot fix from here — but bringing it to the front still beats a dead button.
        if let url = URL(string: "x-apple.systempreferences:"
                                 + "com.apple.settings.PrivacySecurity.extension?Privacy_Accessibility") {
            NSWorkspace.shared.open(url)
        }
    }

    @objc private func openInputMonitoringSettings() {
        // System dialog: adds the app to the Input Monitoring list automatically.
        let answered = CGRequestListenEventAccess()
        rslog("Onboarding: Input Monitoring requested (request returned \(answered))")

        // On macOS 27.3, after the entry had been reset, that call showed nothing at all: no
        // dialog, and the button looked dead (15 December 2026). Same remedy as the row above:
        // open the list as well, so the press always does something the user can see.
        if let url = URL(string: "x-apple.systempreferences:"
                                 + "com.apple.settings.PrivacySecurity.extension?Privacy_ListenEvent") {
            NSWorkspace.shared.open(url)
        }
    }

    @objc private func launchAtLoginChanged(_ sender: NSSwitch) {
        SettingsManager.shared.launchAtLogin = sender.state == .on
        rslog("Onboarding: launch at login = \(sender.state == .on)")
    }

    @objc private func resetTapped() {
        rslog("Onboarding: Reset Permissions pressed")
        onRequestReset?()
        refresh()
    }

    @objc private func continueTapped() {
        if Permissions.allGranted { onAllGranted?() }
        window?.close()   // "Later": nothing is lost, the window can be reopened
    }

    // MARK: - NSWindowDelegate

    func windowWillClose(_ notification: Notification) {
        pollTimer?.invalidate()
        pollTimer = nil
    }
}
