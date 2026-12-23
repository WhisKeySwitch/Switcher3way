import AppKit
import UniformTypeIdentifiers

/// Unified exceptions list (W2): one NSTableView, a segmented filter with live
/// counts (Apps / Never / Always), search, and explicit add/remove buttons.
/// Replaces the three separate ExceptionListEditors from the former tab.
@MainActor
final class ExceptionsPane: NSObject, NSTableViewDataSource, NSTableViewDelegate {
    /// Adapter for a single list: data binding via closures, like the old editor.
    private struct Adapter {
        enum Kind { case apps, words }
        let kind: Kind
        let segmentTitle: () -> String
        let get: () -> [String]
        let set: ([String]) -> Void
        let isProtected: (String) -> Bool
    }

    private var adapters: [Adapter] = []
    private var activeIndex = 0
    private var items: [String] = []          // filtered visible list
    private var query = ""

    private let segments = NSSegmentedControl()
    private let searchField = NSSearchField()
    private let addButton = NSButton()
    private let removeButton = NSButton()
    private let table = ExceptionsTableView()
    /// Name/icon cache keyed by bundle id, to avoid hitting NSWorkspace on every cell vend.
    private var infoCache: [String: (text: String, icon: NSImage?)] = [:]

    override init() {
        super.init()
        adapters = [
            Adapter(kind: .apps,
                    segmentTitle: { L10n.settingsSegApps },
                    get: { SettingsManager.shared.deniedApps },
                    set: { SettingsManager.shared.deniedApps = $0 },
                    isProtected: { AutoSwitchPolicy.protectedApps.contains($0) }),
            Adapter(kind: .words,
                    segmentTitle: { L10n.settingsSegNever },
                    get: { SettingsManager.shared.deniedWords },
                    set: { SettingsManager.shared.deniedWords = $0 },
                    isProtected: { _ in false }),
            Adapter(kind: .words,
                    segmentTitle: { L10n.settingsSegAlways },
                    get: { SettingsManager.shared.alwaysConvertWords },
                    set: { SettingsManager.shared.alwaysConvertWords = $0 },
                    isProtected: { _ in false }),
        ]
    }

    /// Builds the section view: segments → search/add row → table → footnote.
    func makeView() -> NSView {
        segments.segmentCount = adapters.count
        segments.segmentStyle = .texturedRounded
        segments.target = self
        segments.action = #selector(segmentChanged)
        segments.selectedSegment = 0
        segments.translatesAutoresizingMaskIntoConstraints = false

        searchField.placeholderString = L10n.settingsSearch
        searchField.target = self
        searchField.action = #selector(searchChanged)
        searchField.sendsSearchStringImmediately = true
        searchField.translatesAutoresizingMaskIntoConstraints = false

        addButton.bezelStyle = .rounded
        addButton.controlSize = .regular
        addButton.target = self
        addButton.action = #selector(addTapped)
        addButton.translatesAutoresizingMaskIntoConstraints = false

        removeButton.title = "−"
        // Announced by what it does, not as "minus".
        removeButton.setAccessibilityLabel(L10n.commonRemove)
        removeButton.toolTip = L10n.commonRemove
        removeButton.bezelStyle = .rounded
        removeButton.target = self
        removeButton.action = #selector(removeTapped)
        removeButton.isEnabled = false
        removeButton.translatesAutoresizingMaskIntoConstraints = false

        let toolbarRow = NSStackView(views: [searchField, addButton, removeButton])
        toolbarRow.orientation = .horizontal
        toolbarRow.spacing = 6
        toolbarRow.translatesAutoresizingMaskIntoConstraints = false

        let scroll = NSScrollView()
        scroll.hasVerticalScroller = true
        scroll.autohidesScrollers = true
        scroll.borderType = .bezelBorder
        scroll.translatesAutoresizingMaskIntoConstraints = false
        let col = NSTableColumn(identifier: NSUserInterfaceItemIdentifier("col"))
        table.addTableColumn(col)
        table.headerView = nil
        table.rowHeight = 24
        table.dataSource = self
        table.delegate = self
        // What a Mac list is expected to answer: Cmd/Shift selection, Delete, a right-click menu.
        // All three end in `removeSelected`/`remove`, which hold the protected-entry guard.
        table.allowsMultipleSelection = true
        table.onDelete = { [weak self] in self?.removeSelected() }
        table.menuForRows = { [weak self] rows in self?.contextMenu(for: rows) }
        scroll.documentView = table

        let footer = FormUI.footnote(L10n.settingsExceptionsFooter)
        footer.translatesAutoresizingMaskIntoConstraints = false

        let root = NSStackView(views: [segments, toolbarRow, scroll, footer])
        root.orientation = .vertical
        root.alignment = .leading
        root.spacing = 8
        root.distribution = .fill   // extra height goes to the list, not between the rows
        root.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            segments.widthAnchor.constraint(equalTo: root.widthAnchor),
            toolbarRow.widthAnchor.constraint(equalTo: root.widthAnchor),
            scroll.widthAnchor.constraint(equalTo: root.widthAnchor),
            footer.widthAnchor.constraint(equalTo: root.widthAnchor),
            // At least 190 pt; on its own tab the list takes whatever height the window has.
            scroll.heightAnchor.constraint(greaterThanOrEqualToConstant: 190),
        ])
        scroll.setContentHuggingPriority(.defaultLow - 1, for: .vertical)
        for v in [segments, toolbarRow, footer] {
            v.setContentHuggingPriority(.defaultHigh, for: .vertical)
        }

        reload()
        return root
    }

    // MARK: - Data

    private var adapter: Adapter { adapters[activeIndex] }

    /// Re-reads the active list, applies the filter, and updates the segment counts.
    /// Re-reads the lists from settings. Called when something outside this pane changes them —
    /// the learn-from-undo notification action, for instance.
    func refresh() { reload() }

    private func reload() {
        let all = adapter.get()
        if query.isEmpty {
            items = all
        } else {
            let q = query.lowercased()
            items = all.filter {
                $0.lowercased().contains(q) || displayText($0).lowercased().contains(q)
            }
        }
        for (i, a) in adapters.enumerated() {
            segments.setLabel("\(a.segmentTitle()) (\(a.get().count))", forSegment: i)
        }
        addButton.title = adapter.kind == .apps ? "+ \(L10n.settingsAddApp)" : "+ \(L10n.settingsAddWord)"
        table.reloadData()
        updateRemoveButton()
    }

    // MARK: - Table

    func numberOfRows(in tableView: NSTableView) -> Int { items.count }

    func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView? {
        let id = items[row]
        let info = cellInfo(id)
        let cell = NSTableCellView()

        let text = NSTextField(labelWithString: info.text)
        text.lineBreakMode = .byTruncatingTail
        text.translatesAutoresizingMaskIntoConstraints = false
        text.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        cell.addSubview(text)

        var leading: CGFloat = 4
        if adapter.kind == .apps, let icon = info.icon {
            let iv = NSImageView(image: icon)
            iv.translatesAutoresizingMaskIntoConstraints = false
            cell.addSubview(iv)
            NSLayoutConstraint.activate([
                iv.leadingAnchor.constraint(equalTo: cell.leadingAnchor, constant: 3),
                iv.centerYAnchor.constraint(equalTo: cell.centerYAnchor),
                iv.widthAnchor.constraint(equalToConstant: 16),
                iv.heightAnchor.constraint(equalToConstant: 16),
            ])
            leading = 24
        }

        // On the right: for protected entries — an explicit "always off" badge instead of
        // unclear gray text; for regular apps — the bundle id in small gray.
        var trailingView: NSView?
        if adapter.isProtected(id) {
            trailingView = FormUI.betaBadge("🔒 \(L10n.settingsAlwaysOff)")
        } else if adapter.kind == .apps {
            let sub = NSTextField(labelWithString: id)
            sub.font = AppFont.caption
            sub.textColor = .tertiaryLabelColor
            sub.lineBreakMode = .byTruncatingMiddle
            trailingView = sub
        }

        var textTrailing = cell.trailingAnchor
        if let tv = trailingView {
            tv.translatesAutoresizingMaskIntoConstraints = false
            tv.setContentCompressionResistancePriority(.required, for: .horizontal)
            cell.addSubview(tv)
            NSLayoutConstraint.activate([
                tv.trailingAnchor.constraint(equalTo: cell.trailingAnchor, constant: -6),
                tv.centerYAnchor.constraint(equalTo: cell.centerYAnchor),
            ])
            textTrailing = tv.leadingAnchor
        }
        NSLayoutConstraint.activate([
            text.leadingAnchor.constraint(equalTo: cell.leadingAnchor, constant: leading),
            text.trailingAnchor.constraint(lessThanOrEqualTo: textTrailing, constant: -8),
            text.centerYAnchor.constraint(equalTo: cell.centerYAnchor),
        ])
        return cell
    }

    func tableViewSelectionDidChange(_ notification: Notification) {
        updateRemoveButton()
    }

    private func updateRemoveButton() {
        removeButton.isEnabled = !removable(table.selectedRowIndexes).isEmpty
    }

    /// The values behind `rows` that may be removed: in range and not protected. Values, not
    /// indices, because the store can change under the table (learn-from-undo) between the
    /// selection and the removal.
    private func removable(_ rows: IndexSet) -> [String] {
        rows.filter { $0 >= 0 && $0 < items.count }
            .map { items[$0] }
            .filter { !adapter.isProtected($0) }
    }

    /// The one removal path. Protected entries are dropped from the request here, so the
    /// button, the Delete key and the context menu cannot differ on them.
    private func remove(_ rows: IndexSet) {
        let values = Set(removable(rows))
        guard !values.isEmpty else { return }
        var all = adapter.get()                 // re-sync with the live store (learn-from-undo etc.)
        all.removeAll { values.contains($0) }   // remove by value, not by a stale index
        adapter.set(all)
        reload()
    }

    private func removeSelected() { remove(table.selectedRowIndexes) }

    /// Right-click menu for the rows it would act on: the selection when the clicked row is
    /// part of it, otherwise the clicked row alone. Remove is disabled when nothing in them
    /// can be removed, so a protected row shows why nothing happens.
    private func contextMenu(for rows: IndexSet) -> NSMenu? {
        guard !rows.isEmpty else { return nil }
        let menu = NSMenu()
        menu.autoenablesItems = false
        let item = NSMenuItem(title: L10n.commonRemove, action: #selector(removeFromMenu(_:)), keyEquivalent: "")
        item.target = self
        item.representedObject = rows
        item.isEnabled = !removable(rows).isEmpty
        menu.addItem(item)
        return menu
    }

    @objc private func removeFromMenu(_ sender: NSMenuItem) {
        guard let rows = sender.representedObject as? IndexSet else { return }
        remove(rows)
    }

    // MARK: - Actions

    @objc private func segmentChanged() {
        activeIndex = segments.selectedSegment
        query = ""
        searchField.stringValue = ""
        infoCache.removeAll()   // display depends on the list type (apps/words)
        reload()
    }

    @objc private func searchChanged() {
        query = searchField.stringValue.trimmingCharacters(in: .whitespaces)
        reload()
    }

    @objc private func addTapped() {
        switch adapter.kind {
        case .apps: addApp()
        case .words: addWord()
        }
    }

    @objc private func removeTapped() { removeSelected() }

    private func addApp() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        panel.allowedContentTypes = [UTType.application]
        panel.directoryURL = URL(fileURLWithPath: "/Applications")
        guard panel.runModal() == .OK, let url = panel.url,
              let id = Bundle(url: url)?.bundleIdentifier else { return }
        var all = adapter.get()
        guard !all.contains(id) else { return }
        all.append(id)
        adapter.set(all)
        reload()
    }

    private func addWord() {
        let alert = NSAlert()
        alert.messageText = L10n.settingsAddWordPrompt
        let field = NSTextField(frame: NSRect(x: 0, y: 0, width: 220, height: 24))
        alert.accessoryView = field
        alert.addButton(withTitle: L10n.commonAdd)
        alert.addButton(withTitle: L10n.commonCancel)
        alert.window.initialFirstResponder = field
        guard alert.runModal() == .alertFirstButtonReturn else { return }
        let word = field.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
        var all = adapter.get()
        guard !word.isEmpty,
              !all.contains(where: { $0.caseInsensitiveCompare(word) == .orderedSame }) else { return }
        all.append(word)
        adapter.set(all)
        reload()
    }

    // MARK: - Display

    private func cellInfo(_ id: String) -> (text: String, icon: NSImage?) {
        if let cached = infoCache[id] { return cached }
        let info = (text: displayText(id), icon: adapter.kind == .apps ? appIcon(id) : nil)
        infoCache[id] = info
        return info
    }

    private func displayText(_ id: String) -> String {
        guard adapter.kind == .apps else { return id }
        if id.hasSuffix("*") { return L10n.exceptionsWildcard(String(id.dropLast())) }
        if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: id) {
            // FileManager.displayName is localized by the SYSTEM; when the app's interface
            // language differs, we take the neutral bundle name from disk ("Terminal").
            if L10n.namesFollowSystem {
                let name = FileManager.default.displayName(atPath: url.path)
                return name.hasSuffix(".app") ? String(name.dropLast(4)) : name
            }
            return url.deletingPathExtension().lastPathComponent
        }
        return id
    }

    private func appIcon(_ id: String) -> NSImage? {
        guard !id.hasSuffix("*"),
              let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: id) else { return nil }
        return NSWorkspace.shared.icon(forFile: url.path)
    }
}

/// The exceptions table with the two interactions a plain `NSTableView` leaves to its owner:
/// Delete/Backspace on the selection, and a right-click menu for the row under the pointer.
final class ExceptionsTableView: NSTableView {
    var onDelete: (() -> Void)?
    var menuForRows: ((IndexSet) -> NSMenu?)?

    override func keyDown(with event: NSEvent) {
        // 51 = Delete (Backspace), 117 = Forward Delete. Only bare presses: a chord is not ours.
        let bare = event.modifierFlags.intersection([.command, .control, .option]).isEmpty
        if bare, event.keyCode == 51 || event.keyCode == 117, selectedRowIndexes.count > 0 {
            onDelete?()
            return
        }
        super.keyDown(with: event)
    }

    override func menu(for event: NSEvent) -> NSMenu? {
        let row = self.row(at: convert(event.locationInWindow, from: nil))
        guard row >= 0 else { return nil }
        // As Finder does: a right-click outside the selection moves the selection to that row.
        if !selectedRowIndexes.contains(row) {
            selectRowIndexes(IndexSet(integer: row), byExtendingSelection: false)
        }
        return menuForRows?(selectedRowIndexes)
    }
}
