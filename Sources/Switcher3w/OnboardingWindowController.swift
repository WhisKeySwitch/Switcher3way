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

        if window == nil { window = buildWindow() }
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
        title.font = .boldSystemFont(ofSize: 17)
        title.alignment = .center

        let subtitle = NSTextField(wrappingLabelWithString: Permissions.asksForInputMonitoring
                                   ? L10n.onboardingSubtitle : L10n.onboardingSubtitleOne)
        subtitle.font = .systemFont(ofSize: 12)
        subtitle.textColor = .secondaryLabelColor
        subtitle.alignment = .center

        var headerViews: [NSView] = [icon, title, subtitle]

        if showLostNotice {
            let notice = NSTextField(wrappingLabelWithString: L10n.onboardingResetNotice)
            notice.font = .systemFont(ofSize: 11)
            notice.textColor = .systemOrange
            notice.alignment = .center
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
        let step = NSTextField(labelWithString: "")
        step.font = .systemFont(ofSize: 11)
        step.textColor = .tertiaryLabelColor
        stepLabel = step

        let continueBtn = NSButton(title: L10n.onboardingContinue, target: self, action: #selector(continueTapped))
        continueBtn.bezelStyle = .rounded
        continueBtn.keyEquivalent = "\r"

        // Reset sits beside the step label and only with the notice: it is the answer to "System
        // Settings shows the switch on and the app still says missing", and nothing else.
        var footerViews: [NSView] = [step, NSView()]
        if showLostNotice {
            let resetBtn = NSButton(title: L10n.onboardingReset, target: self, action: #selector(resetTapped))
            resetBtn.bezelStyle = .rounded
            footerViews.append(resetBtn)
        }
        footerViews.append(continueBtn)
        let footer = NSStackView(views: footerViews)
        footer.orientation = .horizontal
        footer.translatesAutoresizingMaskIntoConstraints = false

        // macOS 27.3 gives this grant a scope and the app needs the widest one. Say which switch,
        // by Apple's name for it, and that the alarming dialog is the expected one.
        var belowBox: [NSView] = []
        if pane == .protectionOverride {
            let hint = FormUI.footnote(L10n.onboardingAccessibilityHint273)
            hint.alignment = .left
            belowBox.append(hint)
        }

        let stack = NSStackView(views: headerViews + [box] + belowBox + [footer])
        stack.orientation = .vertical
        stack.alignment = .centerX
        stack.spacing = 10
        stack.setCustomSpacing(16, after: subtitle)
        stack.setCustomSpacing(belowBox.isEmpty ? 14 : 8, after: box)
        if let hint = belowBox.last { stack.setCustomSpacing(14, after: hint) }
        stack.translatesAutoresizingMaskIntoConstraints = false

        let content = NSView()
        content.translatesAutoresizingMaskIntoConstraints = false
        content.addSubview(stack)
        NSLayoutConstraint.activate([
            content.widthAnchor.constraint(equalToConstant: 420),
            stack.topAnchor.constraint(equalTo: content.topAnchor, constant: 18),
            stack.bottomAnchor.constraint(equalTo: content.bottomAnchor, constant: -20),
            stack.leadingAnchor.constraint(equalTo: content.leadingAnchor, constant: 24),
            stack.trailingAnchor.constraint(equalTo: content.trailingAnchor, constant: -24),
            box.widthAnchor.constraint(equalTo: stack.widthAnchor),
            footer.widthAnchor.constraint(equalTo: stack.widthAnchor),
        ] + belowBox.map { $0.widthAnchor.constraint(equalTo: stack.widthAnchor, constant: -8) })

        let vc = NSViewController()
        vc.view = content
        let win = NSWindow(contentViewController: vc)
        win.styleMask = [.titled, .closable]
        win.title = L10n.onboardingTitle
        win.isReleasedWhenClosed = false
        win.level = .floating
        win.delegate = self
        return win
    }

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
        bubbleLabel.font = .boldSystemFont(ofSize: 11)
        bubbleLabel.alignment = .center
        bubbleLabel.translatesAutoresizingMaskIntoConstraints = false
        bubble.addSubview(bubbleLabel)
        NSLayoutConstraint.activate([
            bubbleLabel.centerXAnchor.constraint(equalTo: bubble.centerXAnchor),
            bubbleLabel.centerYAnchor.constraint(equalTo: bubble.centerYAnchor),
        ])

        let titleLabel = NSTextField(labelWithString: title)
        titleLabel.font = .boldSystemFont(ofSize: 13)
        let subLabel = NSTextField(wrappingLabelWithString: subtitle)
        subLabel.font = .systemFont(ofSize: 11)
        subLabel.textColor = .secondaryLabelColor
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

    /// Redraws the rows to match the current permission state.
    private func refresh() {
        updateRow(bubble: accBubble, trailing: accTrailing, granted: accGranted,
                  number: 1, action: #selector(openAccessibilitySettings))
        updateRow(bubble: inpBubble, trailing: inpTrailing, granted: inpGranted,
                  number: 2, action: #selector(openInputMonitoringSettings))
        inpTrailingShowsGranted = inpGranted

        let total = steps
        let granted = (accGranted ? 1 : 0) + (Permissions.asksForInputMonitoring && inpGranted ? 1 : 0)
        if granted == total {
            stepLabel?.stringValue = L10n.permissionsOkText
            SettingsManager.shared.permissionsWereGranted = true
        } else {
            stepLabel?.stringValue = L10n.onboardingStep(min(granted + 1, total), total)
        }
    }

    private func updateRow(bubble: NSView?, trailing: NSStackView?, granted: Bool,
                           number: Int, action: Selector) {
        guard let bubble, let trailing else { return }
        if let label = bubble.subviews.first as? NSTextField {
            label.stringValue = granted ? "✓" : "\(number)"
            label.textColor = granted ? .white : .secondaryLabelColor
        }
        bubble.layer?.backgroundColor = granted ? NSColor.controlAccentColor.cgColor : nil
        bubble.layer?.borderWidth = granted ? 0 : 1.5
        bubble.layer?.borderColor = NSColor.tertiaryLabelColor.cgColor

        let showsGranted = trailing.arrangedSubviews.first is NSTextField
        guard showsGranted != granted else { return }
        trailing.arrangedSubviews.forEach { $0.removeFromSuperview() }
        if granted {
            let label = NSTextField(labelWithString: L10n.onboardingGranted)
            label.font = .boldSystemFont(ofSize: 11)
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
        CGRequestListenEventAccess()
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
