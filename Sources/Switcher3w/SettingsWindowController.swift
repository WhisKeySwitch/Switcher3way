import AppKit
import Switcher3wCore
import Carbon

/// Settings window: toolbar tabs in the System Settings style (W1/W2),
/// grouped forms with switches instead of bare checkboxes.
@MainActor
final class SettingsWindowController {
    private var window: NSWindow?
    private var tabController: NSTabViewController?
    private var statusSwitch: NSSwitch?
    private var statusTitleLabel: NSTextField?
    private var caretFlagSwitch: NSSwitch?
    private var exceptionsPane: ExceptionsPane?

    /// Re-reads the exception lists into the open pane (if any) after an external change.
    func reloadExceptions() { exceptionsPane?.refresh() }

    /// Callback for updating the menu
    var onAutoSwitchChanged: ((Bool) -> Void)?
    var onPerAppLayoutChanged: ((Bool) -> Void)?
    var onLanguageChanged: (() -> Void)?
    var onTriggerChanged: (() -> Void)?
    var onAutoConvertChanged: ((Bool) -> Void)?
    var onRemoteDesktopChanged: ((Bool) -> Void)?
    var onCaretFlagChanged: ((Bool) -> Void)?

    private let tabWidth: CGFloat = 500

    /// Opens Settings on its About tab: the status menu's About item. An accessory app has no
    /// application menu to hold About, so it lives here and the menu points at it.
    func showAbout() {
        showWindow()
        // Found by what it is, not by where it sits, so a tab added before it cannot misdirect.
        guard let tabs = tabController,
              let index = tabs.tabViewItems.firstIndex(where: { $0.label == L10n.settingsTabAbout })
        else { return }
        tabs.selectedTabViewItemIndex = index
    }

    func showWindow() {
        if let window {
            window.makeKeyAndOrderFront(nil)
            NSApp.activate(ignoringOtherApps: true)
            return
        }

        let tabVC = NSTabViewController()
        tabController = tabVC
        tabVC.tabStyle = .toolbar
        // Tab order: General / Auto-fix / Exceptions / Advanced / About. Exceptions has its own tab
        // since the Enter and Tab switches filled Auto-fix (December 2026).
        // The other tabs are built first: the Exceptions tab is as tall as the tallest of them, so
        // its list has the window's height to fill instead of leaving it empty below.
        let general = buildGeneralTab()
        let autofix = buildAutofixTab()
        let advanced = buildAdvancedTab()
        let about = buildAboutTab()
        let tallest = [general, autofix, advanced, about]
            .map { v -> CGFloat in v.layoutSubtreeIfNeeded(); return v.fittingSize.height }
            .max() ?? 0
        tabVC.addTabViewItem(makeTab(title: L10n.settingsTabGeneral, symbol: "gearshape", view: general))
        tabVC.addTabViewItem(makeTab(title: L10n.settingsTabAutofix, symbol: "wand.and.stars", view: autofix))
        tabVC.addTabViewItem(makeTab(title: L10n.settingsGroupExceptions, symbol: "list.bullet.rectangle",
                                     view: buildExceptionsTab(height: tallest)))
        tabVC.addTabViewItem(makeTab(title: L10n.settingsTabAdvanced, symbol: "slider.horizontal.3",
                                     view: advanced))
        tabVC.addTabViewItem(makeTab(title: L10n.settingsTabAbout, symbol: "info.circle", view: about))

        // Closes on Esc and Cmd+W. The title is the selected tab's name, as in System Settings:
        // the tab view controller takes it from the selected controller's title.
        let win = KeyClosableWindow(contentViewController: tabVC)
        win.styleMask = [.titled, .closable]
        win.toolbarStyle = .preference
        win.title = L10n.settingsTabGeneral
        win.center()
        win.isReleasedWhenClosed = false
        win.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)

        window = win
    }

    /// Tab wrapper: a view controller with an SF Symbol icon and a computed
    /// preferredContentSize (the toolbar style resizes the window to it).
    private func makeTab(title: String, symbol: String, view: NSView) -> NSTabViewItem {
        let vc = NSViewController()
        vc.view = view
        // NSTabViewController in the toolbar style takes the window title from the title
        // of the selected controller — without it the window is called "Untitled".
        vc.title = title
        view.layoutSubtreeIfNeeded()
        vc.preferredContentSize = NSSize(width: tabWidth, height: view.fittingSize.height)
        let item = NSTabViewItem(viewController: vc)
        item.label = title
        item.image = NSImage(systemSymbolName: symbol, accessibilityDescription: title)
        return item
    }

    /// Tab skeleton: a vertical stack of sections with padding, fixed width.
    /// `fillsHeight`: the content reaches the bottom of the tab, so a section that can grow (the
    /// exceptions list) takes the height the window has; otherwise it is pinned to the top.
    private func makeTabRoot(_ sections: [NSView],
                             alignment: NSLayoutConstraint.Attribute = .leading,
                             fillsHeight: Bool = false) -> NSView {
        let root = NSView()
        root.translatesAutoresizingMaskIntoConstraints = false
        let stack = NSStackView(views: sections)
        stack.orientation = .vertical
        stack.alignment = alignment
        stack.spacing = 12
        if fillsHeight { stack.distribution = .fill }
        stack.translatesAutoresizingMaskIntoConstraints = false
        root.addSubview(stack)
        NSLayoutConstraint.activate([
            root.widthAnchor.constraint(equalToConstant: tabWidth),
            stack.topAnchor.constraint(equalTo: root.topAnchor, constant: 16),
            // Pin content to the top: "<=" instead of "=". fittingSize still gives the
            // natural tab height (the minimum where root.bottom >= stack.bottom+18),
            // but when the window is stretched to the tallest tab, the extra height goes DOWN
            // as empty space rather than stretching the boxes and centering lone rows.
            fillsHeight
                ? stack.bottomAnchor.constraint(equalTo: root.bottomAnchor, constant: -18)
                : stack.bottomAnchor.constraint(lessThanOrEqualTo: root.bottomAnchor, constant: -18),
            stack.leadingAnchor.constraint(equalTo: root.leadingAnchor, constant: 16),
            stack.trailingAnchor.constraint(equalTo: root.trailingAnchor, constant: -16),
        ])
        for s in sections {
            s.widthAnchor.constraint(equalTo: stack.widthAnchor).isActive = true
        }
        return root
    }

    /// Update the master switch state from outside (menu / pause)
    func updateAutoSwitchState(_ enabled: Bool) {
        statusSwitch?.state = enabled ? .on : .off
        statusTitleLabel?.stringValue = enabled ? L10n.settingsStatusOn : L10n.settingsStatusOff
    }

    /// Update the "caret flag" switch from outside (when toggled from the menu)
    func updateCaretFlagState(_ enabled: Bool) {
        caretFlagSwitch?.state = enabled ? .on : .off
    }

    // MARK: - General tab (W1)

    private func buildGeneralTab() -> NSView {
        let settings = SettingsManager.shared

        // Status card: master toggle, promoted from a bare checkbox.
        let statusBox = FormBox()
        let sw = FormUI.makeSwitch(isOn: settings.autoSwitchEnabled,
                                   target: self, action: #selector(autoSwitchChanged))
        statusSwitch = sw
        let statusRow = FormUI.row(title: settings.autoSwitchEnabled ? L10n.settingsStatusOn : L10n.settingsStatusOff,
                                   subtitle: L10n.settingsHotkey, titleBold: true, control: sw)
        statusTitleLabel = FormUI.titleLabel(in: statusRow)
        statusBox.addRow(statusRow)

        // "Trigger" section
        let triggerBox = FormBox()
        let triggerPopup = NSPopUpButton()
        populateTriggerPopup(triggerPopup)
        triggerPopup.target = self
        triggerPopup.action = #selector(triggerChanged)
        triggerBox.addRow(FormUI.row(title: L10n.settingsConvertWith, control: triggerPopup))
        triggerBox.addRow(FormUI.row(title: L10n.settingsTriggerRightOnly,
                                     control: FormUI.makeSwitch(isOn: settings.triggerRightOnly,
                                                                target: self, action: #selector(triggerRightOnlyChanged))))
        triggerBox.addRow(FormUI.row(title: L10n.settingsTriggerDoubleTap,
                                     control: FormUI.makeSwitch(isOn: settings.triggerDoubleTap,
                                                                target: self, action: #selector(triggerDoubleTapChanged))))

        triggerBox.addRow(FormUI.row(title: L10n.settingsConversionChip,
                                     control: FormUI.makeSwitch(isOn: settings.conversionChip,
                                                                target: self, action: #selector(conversionChipChanged))))

        // The manual trigger is now fully N-way (cycles candidates over all installed
        // layouts); the fixed Layout 1/2 pair is gone — the corresponding row was removed.

        // "System" section
        let systemBox = FormBox()
        systemBox.addRow(FormUI.row(title: L10n.settingsLaunchAtLogin,
                                    control: FormUI.makeSwitch(isOn: settings.launchAtLogin,
                                                               target: self, action: #selector(launchAtLoginChanged))))
        systemBox.addRow(FormUI.row(title: L10n.settingsPerAppLayout,
                                    control: FormUI.makeSwitch(isOn: settings.perAppLayout,
                                                               target: self, action: #selector(perAppLayoutChanged))))
#if !SWITCHER_APPSTORE && !SWITCHER_TRIAL
        // No automatic-update preference in the App Store flavour: there is nothing it could
        // control, and offering a dead switch is worse than offering none.
        systemBox.addRow(FormUI.row(title: L10n.settingsCheckUpdates,
                                    control: FormUI.makeSwitch(isOn: settings.checkForUpdates,
                                                               target: self, action: #selector(checkUpdatesChanged))))
#endif
        let langPopup = NSPopUpButton()
        populateLanguagePopup(langPopup)
        langPopup.target = self
        langPopup.action = #selector(languageChanged)
        systemBox.addRow(FormUI.row(title: L10n.settingsLanguage, control: langPopup))

        return makeTabRoot([
            statusBox,
            FormUI.sectionHeader(L10n.settingsGroupTrigger),
            triggerBox,
            FormUI.footnote(L10n.settingsTriggerHint),
            FormUI.sectionHeader(L10n.settingsGroupSystem),
            systemBox,
        ])
    }


    // MARK: - Auto-fix tab (W2)

    private func buildAutofixTab() -> NSView {
        let settings = SettingsManager.shared

        // Auto-fix master card (no beta badge — the feature has shipped).
        let masterBox = FormBox()
        masterBox.addRow(FormUI.row(title: L10n.settingsAutofixTitle,
                                    subtitle: L10n.settingsAutofixSubtitle,
                                    titleBold: true,
                                    control: FormUI.makeSwitch(isOn: settings.autoConvert,
                                                               target: self, action: #selector(autoConvertChanged))))
        // Optional and off by default: the one thing the app does to text in the right layout.
        let capitals = FormUI.makeSwitch(isOn: settings.fixTwoCapitals,
                                         target: self, action: #selector(fixTwoCapitalsChanged))
        capitals.isEnabled = settings.autoConvert      // it rides on auto-fix, and does nothing without it
        fixTwoCapitalsSwitch = capitals
        masterBox.addRow(FormUI.row(title: L10n.settingsFixTwoCapitals,
                                    subtitle: L10n.settingsFixTwoCapitalsHint,
                                    control: capitals))
        // A word ended with Enter (on by default) or Tab (off by default) is held and corrected
        // before the key goes through (openspec/changes/archive/2026-12-25-convert-a-word-sent-with-enter).
        let onEnter = FormUI.makeSwitch(isOn: settings.convertOnEnter,
                                        target: self, action: #selector(convertOnEnterChanged))
        onEnter.isEnabled = settings.autoConvert
        convertOnEnterSwitch = onEnter
        masterBox.addRow(FormUI.row(title: L10n.settingsConvertOnEnter,
                                    subtitle: L10n.settingsConvertOnEnterHint,
                                    control: onEnter))
        let onTab = FormUI.makeSwitch(isOn: settings.convertOnTab,
                                      target: self, action: #selector(convertOnTabChanged))
        onTab.isEnabled = settings.autoConvert
        convertOnTabSwitch = onTab
        masterBox.addRow(FormUI.row(title: L10n.settingsConvertOnTab,
                                    subtitle: L10n.settingsConvertOnTabHint,
                                    control: onTab))

        // Language for uk/ru-ambiguous words (phrase-aware-ambiguity): Ukrainian (default) /
        // Russian / do not convert. Read live — no restart needed.
        let ambiguousBox = FormBox()
        let ambiguousPopup = NSPopUpButton()
        populateAmbiguousPopup(ambiguousPopup)
        ambiguousPopup.target = self
        ambiguousPopup.action = #selector(ambiguousLangChanged)
        ambiguousBox.addRow(FormUI.row(title: L10n.settingsAmbiguousLang,
                                       subtitle: L10n.settingsAmbiguousLangHint,
                                       control: ambiguousPopup))

        // Experimental toggles (caret flag, remote desktop) moved to Advanced; the exceptions list
        // has its own tab.
        return makeTabRoot([masterBox, ambiguousBox])
    }

    // MARK: - Exceptions tab

    /// The unified exceptions list with its segmented filter, alone on its tab. The window title
    /// names the tab, so there is no section header above it.
    private func buildExceptionsTab(height: CGFloat) -> NSView {
        let pane = ExceptionsPane()
        exceptionsPane = pane
        let root = makeTabRoot([pane.makeView()], fillsHeight: true)
        root.heightAnchor.constraint(greaterThanOrEqualToConstant: height).isActive = true
        return root
    }

    // MARK: - About tab

    private func buildAboutTab() -> NSView {
        let titleLabel = NSTextField(labelWithString: "Switcher3way")
        titleLabel.font = AppFont.appName
        titleLabel.alignment = .center

        let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "?"
        let devTag = Bundle.main.infoDictionary?["RSDevTag"] as? String ?? ""
        let versionLabel = NSTextField(labelWithString: "v\(version)\(devTag)")
        versionLabel.font = AppFont.callout
        versionLabel.textColor = .secondaryLabelColor
        versionLabel.alignment = .center

        // Tagline under the version.
        let taglineLabel = NSTextField(labelWithString: L10n.settingsVersion)
        taglineLabel.font = AppFont.callout
        taglineLabel.textColor = .secondaryLabelColor
        taglineLabel.alignment = .center

        // All buttons (Star on GitHub / Donate / Contact / Check for Updates) removed in the Switcher3way fork.
        return makeTabRoot([titleLabel, versionLabel, taglineLabel], alignment: .centerX)
    }

    // MARK: - Advanced tab

    private func buildAdvancedTab() -> NSView {
        let settings = SettingsManager.shared
        var sections: [NSView] = []

        // Experimental toggles at the top of Advanced (moved from Auto-fix).
        // Caret flag (issue #10)
        let caretBox = FormBox()
        let cfSwitch = FormUI.makeSwitch(isOn: settings.caretFlag,
                                         target: self, action: #selector(caretFlagChanged))
        caretFlagSwitch = cfSwitch
        caretBox.addRow(FormUI.row(title: L10n.settingsAutofixCaretFlag,
                                   badge: L10n.commonBeta, control: cfSwitch))
        sections.append(caretBox)

        // Remote desktop mode deferred to 2.5 — the block is hidden behind a flag (for testing).
        if settings.showRemoteDesktopBeta {
            let remoteBox = FormBox()
            remoteBox.addRow(FormUI.row(title: L10n.menuRemoteDesktop,
                                        subtitle: L10n.settingsRemoteDesktopHint,
                                        control: FormUI.makeSwitch(isOn: settings.remoteDesktopMode,
                                                                   target: self, action: #selector(remoteDesktopChanged))))
            sections.append(remoteBox)
        }

        let debugBox = FormBox()
        debugBox.addRow(FormUI.row(title: L10n.settingsDebugLog,
                                   control: FormUI.makeSwitch(isOn: settings.debugLogEnabled,
                                                              target: self, action: #selector(debugLogChanged))))
        sections.append(debugBox)

        let showLogBtn = NSButton(title: L10n.settingsShowLog, target: self, action: #selector(showLogFile))
        showLogBtn.bezelStyle = .rounded
        sections.append(showLogBtn)

        let pathLabel = FormUI.footnote(logFilePath())
        pathLabel.isSelectable = true
        sections.append(pathLabel)

        return makeTabRoot(sections)
    }

    // MARK: - Ambiguous-language Popup (Auto-fix)

    private func populateAmbiguousPopup(_ popup: NSPopUpButton) {
        popup.removeAllItems()
        // Own-language names, matching the interface-language dropdown convention. Ukrainian and
        // Russian are always offered, as before; Bulgarian when a Bulgarian layout is enabled, or
        // when it is the stored choice — opening Settings must never rewrite the setting.
        let stored = SettingsManager.shared.ambiguousLang
        let enabled = Set(LayoutSwitcher.installedLayouts().compactMap {
            LayoutSwitcher.languageCode($0).map { String($0.prefix(2)) }
        })
        var options: [(id: String, title: String)] = ["uk", "ru", "bg"]
            .filter { ["uk", "ru"].contains($0) || enabled.contains($0) || stored == $0 }
            .compactMap { code in LanguageProfile.of(code).map { (code, $0.nativeName) } }
        options.append(("off", L10n.settingsAmbiguousOff))
        for option in options {
            popup.addItem(withTitle: option.title)
            popup.menu?.items.last?.representedObject = option.id as NSString
        }
        selectItem(in: popup, matching: SettingsManager.shared.ambiguousLang)
    }

    @objc private func ambiguousLangChanged(_ sender: NSPopUpButton) {
        let id = (sender.selectedItem?.representedObject as? String) ?? "uk"
        SettingsManager.shared.ambiguousLang = id
        rslog("Settings: ambiguousLang = \(id)")
    }

    // MARK: - Language Popup

    private func populateLanguagePopup(_ popup: NSPopUpButton) {
        popup.removeAllItems()
        popup.addItem(withTitle: "🌐 \(L10n.settingsLanguageAuto)")
        popup.menu?.items.last?.representedObject = "" as NSString

        for lang in L10n.languageNames {
            popup.addItem(withTitle: lang.name)
            popup.menu?.items.last?.representedObject = lang.code as NSString
        }

        selectItem(in: popup, matching: SettingsManager.shared.interfaceLanguage)
    }

    /// Selects the popup item whose representedObject == id (or the first one when id is empty)
    private func selectItem(in popup: NSPopUpButton, matching id: String) {
        if id.isEmpty {
            popup.selectItem(at: 0)
            return
        }
        for (i, item) in popup.itemArray.enumerated() {
            if (item.representedObject as? String) == id {
                popup.selectItem(at: i)
                return
            }
        }
        popup.selectItem(at: 0)
    }

    // MARK: - Trigger Popup

    private func populateTriggerPopup(_ popup: NSPopUpButton) {
        popup.removeAllItems()
        // The choices live in L10n so the conversion chip's undo hint names the same key.
        let items = L10n.triggerChoices
        let comboItems = L10n.triggerComboChoices
        for it in items {
            popup.addItem(withTitle: it.title)
            popup.menu?.items.last?.representedObject = it.key as NSString
        }
        popup.menu?.addItem(.separator())
        for it in comboItems {
            popup.addItem(withTitle: it.title)
            popup.menu?.items.last?.representedObject = it.key as NSString
        }
        selectItem(in: popup, matching: SettingsManager.shared.triggerKey)
    }

    // MARK: - Actions

    @objc private func conversionChipChanged(_ sender: NSSwitch) {
        SettingsManager.shared.conversionChip = sender.state == .on
        onCaretFlagChanged?(SettingsManager.shared.caretFlag)   // re-syncs the shared indicator panel
    }

    @objc private func autoSwitchChanged(_ sender: NSSwitch) {
        let enabled = sender.state == .on
        SettingsManager.shared.autoSwitchEnabled = enabled
        statusTitleLabel?.stringValue = enabled ? L10n.settingsStatusOn : L10n.settingsStatusOff
        onAutoSwitchChanged?(enabled)
    }

#if !SWITCHER_APPSTORE && !SWITCHER_TRIAL
    @objc private func checkUpdatesChanged(_ sender: NSSwitch) {
        SettingsManager.shared.checkForUpdates = sender.state == .on
        UpdateChecker.shared.startSchedule()   // apply immediately: starts or stops the daily timer
    }
#endif

    @objc private func launchAtLoginChanged(_ sender: NSSwitch) {
        SettingsManager.shared.launchAtLogin = sender.state == .on
    }

    @objc private func languageChanged(_ sender: NSPopUpButton) {
        let langCode = (sender.selectedItem?.representedObject as? String) ?? ""
        SettingsManager.shared.interfaceLanguage = langCode  // calls L10n.reloadLanguage()
        onLanguageChanged?()  // rebuild the status-bar menu for the new language
        // Recreate the window to apply the new language
        window?.close()
        window = nil
        showWindow()
    }

    @objc private func perAppLayoutChanged(_ sender: NSSwitch) {
        let enabled = sender.state == .on
        SettingsManager.shared.perAppLayout = enabled
        onPerAppLayoutChanged?(enabled)
    }

    @objc private func triggerChanged(_ sender: NSPopUpButton) {
        SettingsManager.shared.triggerKey = (sender.selectedItem?.representedObject as? String) ?? "option"
        onTriggerChanged?()
    }

    @objc private func triggerRightOnlyChanged(_ sender: NSSwitch) {
        SettingsManager.shared.triggerRightOnly = sender.state == .on
        onTriggerChanged?()
    }

    @objc private func triggerDoubleTapChanged(_ sender: NSSwitch) {
        SettingsManager.shared.triggerDoubleTap = sender.state == .on
        onTriggerChanged?()
    }

    private weak var fixTwoCapitalsSwitch: NSSwitch?

    @objc private func fixTwoCapitalsChanged(_ sender: NSSwitch) {
        SettingsManager.shared.fixTwoCapitals = sender.state == .on
        NWay.resolver.repairsLayoutOnlySlips = sender.state == .on
    }

    private weak var convertOnEnterSwitch: NSSwitch?
    private weak var convertOnTabSwitch: NSSwitch?

    @objc private func convertOnEnterChanged(_ sender: NSSwitch) {
        SettingsManager.shared.convertOnEnter = sender.state == .on
    }

    @objc private func convertOnTabChanged(_ sender: NSSwitch) {
        SettingsManager.shared.convertOnTab = sender.state == .on
    }

    @objc private func autoConvertChanged(_ sender: NSSwitch) {
        let enabled = sender.state == .on
        SettingsManager.shared.autoConvert = enabled
        fixTwoCapitalsSwitch?.isEnabled = enabled
        convertOnEnterSwitch?.isEnabled = enabled
        convertOnTabSwitch?.isEnabled = enabled
        onAutoConvertChanged?(enabled)
    }

    @objc private func remoteDesktopChanged(_ sender: NSSwitch) {
        let enabled = sender.state == .on
        SettingsManager.shared.remoteDesktopMode = enabled
        onRemoteDesktopChanged?(enabled)
    }

    @objc private func caretFlagChanged(_ sender: NSSwitch) {
        let enabled = sender.state == .on
        SettingsManager.shared.caretFlag = enabled
        onCaretFlagChanged?(enabled)
    }

    @objc private func debugLogChanged(_ sender: NSSwitch) {
        SettingsManager.shared.debugLogEnabled = sender.state == .on
    }

    @objc private func showLogFile() {
        let path = logFilePath()
        if FileManager.default.fileExists(atPath: path) {
            NSWorkspace.shared.selectFile(path, inFileViewerRootedAtPath: "")
        } else {
            let alert = NSAlert()
            alert.messageText = "Log file not found"
            alert.informativeText = "Enable debug logging first."
            alert.runModal()
        }
    }

    private func logFilePath() -> String {
        let logDir = NSHomeDirectory() + "/Library/Logs/Switcher3w"
        return logDir + "/switcher3w.log"
    }
}
