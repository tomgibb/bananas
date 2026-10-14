import AppKit
import ClassicUI

/// Unified Metal + MilkDrop preset row for the companion browser.
enum VisualizerBrowserItem: Equatable {
    case metal(VisualizerEffect)
    case milkDrop(MilkDropPresetEntry)

    var name: String {
        switch self {
        case .metal(let effect): return effect.title
        case .milkDrop(let entry): return entry.name
        }
    }

    var category: String {
        switch self {
        case .metal: return "Metal"
        case .milkDrop(let entry): return entry.category
        }
    }

    var subcategory: String {
        switch self {
        case .metal: return "Effects"
        case .milkDrop(let entry): return entry.subcategory
        }
    }

    /// Stable id for selection restore / equality across reloads.
    var identity: String {
        switch self {
        case .metal(let effect): return "metal:\(effect.rawValue)"
        case .milkDrop(let entry): return "milk:\(entry.path)"
        }
    }

    var milkPath: String? {
        if case .milkDrop(let entry) = self { return entry.path }
        return nil
    }

    var searchText: String {
        "\(name) \(category) \(subcategory)".lowercased()
    }
}

/// Companion window: Metal + MilkDrop presets (curated keepers, or full CotC editor).
final class MilkDropBrowserController: NSObject, NSWindowDelegate, NSTableViewDataSource, NSTableViewDelegate, NSTextFieldDelegate {
    enum Mode {
        /// Curated keepers + Metal (Metal listed last).
        case player
        /// Full culled CotC index with Keep checkboxes + Submit.
        case editor
    }

    var mode: Mode = .player
    var onPick: ((VisualizerBrowserItem) -> Void)?
    var currentIdentity: String?

    private var window: ClassicWindow?
    private var searchField: ClassicTextField?
    private var table: NSTableView?
    private var statusLabel: NSTextField?
    private var submitButton: ClassicButton?
    private var creditsButton: NSButton?
    private var creditsPanel: ClassicWindow?

    private var allItems: [VisualizerBrowserItem] = []
    private var rows: [VisualizerBrowserItem] = []
    private var loadGeneration = 0
    private var ignoreSelectionChange = false
    /// CotC path → friendly display name.
    private var pendingKeepers: [String: String] = [:]

    private static let listFont = ClassicTypography.charcoal(ofSize: 12)
    /// Narrow companion list. Sits beside the visualizer instead of on top of it.
    private static let panelWidth: CGFloat = 280
    private static let minPanelWidth: CGFloat = 220
    private static let creditsURL = URL(string: "https://github.com/projectM-visualizer/presets-cream-of-the-crop")!

    func show(relativeTo host: NSWindow?) {
        if mode == .editor {
            pendingKeepers = MilkDropPresetCatalog.loadKeepers()
            if pendingKeepers.isEmpty {
                pendingKeepers = MilkDropPresetCatalog.resolvedKeepers()
            }
        }
        if let window {
            window.title = mode == .editor ? "Presets (Editor)" : "Presets"
            rebuildCatalog()
            configureEditorChrome()
            reloadRows(selectCurrent: true)
            updateStatusLine()
            place(window, beside: host)
            window.makeKeyAndOrderFront(nil)
            searchField?.window?.makeFirstResponder(searchField)
            return
        }

        let panel = ClassicWindow(
            title: mode == .editor ? "Presets (Editor)" : "Presets",
            contentSize: NSSize(width: Self.panelWidth, height: 440)
        )
        panel.isUserResizable = true
        panel.minSize = NSSize(width: Self.minPanelWidth, height: 280)
        panel.isReleasedWhenClosed = false
        panel.delegate = self
        panel.appearance = NSAppearance(named: .aqua)

        let content = panel.bodyView
        ClassicLayout.paintWindowBackground(content)
        content.appearance = NSAppearance(named: .aqua)

        let tableView = NSTableView()
        tableView.headerView = nil
        tableView.rowHeight = 24
        tableView.allowsEmptySelection = true
        tableView.allowsMultipleSelection = false
        tableView.dataSource = self
        tableView.delegate = self
        tableView.target = self
        tableView.usesAlternatingRowBackgroundColors = false
        tableView.backgroundColor = NSColor.white
        tableView.appearance = NSAppearance(named: .aqua)
        tableView.selectionHighlightStyle = .regular

        let keepCol = NSTableColumn(identifier: NSUserInterfaceItemIdentifier("keep"))
        keepCol.title = "Keep"
        keepCol.width = 44
        keepCol.minWidth = 44
        keepCol.maxWidth = 52
        tableView.addTableColumn(keepCol)

        let nameCol = NSTableColumn(identifier: NSUserInterfaceItemIdentifier("name"))
        nameCol.title = "Preset"
        nameCol.width = Self.panelWidth - 48
        nameCol.minWidth = 80
        nameCol.resizingMask = .autoresizingMask
        tableView.addTableColumn(nameCol)

        let scroll = ClassicScrollView()
        scroll.documentView = tableView
        scroll.hasVerticalScroller = true
        scroll.hasHorizontalScroller = false
        scroll.autohidesScrollers = true
        scroll.translatesAutoresizingMaskIntoConstraints = false
        scroll.appearance = NSAppearance(named: .aqua)
        table = tableView

        let status = NSTextField(labelWithString: "")
        status.font = Self.listFont
        status.textColor = .black
        status.drawsBackground = false
        status.isBezeled = false
        status.lineBreakMode = .byTruncatingTail
        status.translatesAutoresizingMaskIntoConstraints = false
        statusLabel = status

        let search = ClassicTextField(placeholder: "Search presets…")
        search.font = Self.listFont
        search.textColor = .black
        search.delegate = self
        search.target = self
        search.action = #selector(searchChanged)
        search.translatesAutoresizingMaskIntoConstraints = false
        searchField = search

        let credits = NSButton(title: "CREDITS", target: self, action: #selector(showCredits))
        credits.translatesAutoresizingMaskIntoConstraints = false
        credits.bezelStyle = .shadowlessSquare
        credits.isBordered = false
        credits.font = ClassicTypography.genevaExact(ofSize: 12)
        credits.contentTintColor = .black
        credits.setButtonType(.momentaryChange)
        credits.setContentHuggingPriority(.required, for: .horizontal)
        credits.setContentCompressionResistancePriority(.required, for: .horizontal)
        creditsButton = credits

        let submit = ClassicButton(title: "Submit")
        submit.target = self
        submit.action = #selector(submitKeepers)
        submit.translatesAutoresizingMaskIntoConstraints = false
        submitButton = submit

        content.addSubview(scroll)
        content.addSubview(status)
        content.addSubview(search)
        content.addSubview(credits)
        content.addSubview(submit)

        NSLayoutConstraint.activate([
            scroll.leadingAnchor.constraint(equalTo: content.leadingAnchor, constant: 12),
            scroll.trailingAnchor.constraint(equalTo: content.trailingAnchor, constant: -12),
            scroll.topAnchor.constraint(equalTo: content.topAnchor, constant: 12),
            scroll.bottomAnchor.constraint(equalTo: status.topAnchor, constant: -8),

            status.leadingAnchor.constraint(equalTo: content.leadingAnchor, constant: 12),
            status.trailingAnchor.constraint(lessThanOrEqualTo: submit.leadingAnchor, constant: -8),
            status.centerYAnchor.constraint(equalTo: submit.centerYAnchor),

            submit.trailingAnchor.constraint(equalTo: content.trailingAnchor, constant: -12),
            submit.bottomAnchor.constraint(equalTo: search.topAnchor, constant: -8),

            search.leadingAnchor.constraint(equalTo: content.leadingAnchor, constant: 12),
            search.bottomAnchor.constraint(equalTo: content.bottomAnchor, constant: -12),
            search.widthAnchor.constraint(greaterThanOrEqualToConstant: 80),

            credits.leadingAnchor.constraint(equalTo: search.trailingAnchor, constant: 10),
            credits.centerYAnchor.constraint(equalTo: search.centerYAnchor),
            credits.trailingAnchor.constraint(equalTo: content.trailingAnchor, constant: -12),
        ])

        window = panel
        rebuildCatalog()
        configureEditorChrome()
        reloadRows(selectCurrent: true)
        updateStatusLine()

        place(panel, beside: host)
        panel.makeKeyAndOrderFront(nil)
        search.window?.makeFirstResponder(search)
    }

    /// Park the list beside the visualizer. Right, then left, then below, then above.
    /// Overlap only when none of those fit on screen.
    private func place(_ panel: NSWindow, beside host: NSWindow?) {
        guard let host else {
            panel.center()
            return
        }
        let gap: CGFloat = 8
        let screen = host.screen ?? panel.screen ?? NSScreen.main
        let visible = screen?.visibleFrame ?? panel.frame
        let size = panel.frame.size

        func onScreen(_ point: NSPoint) -> Bool {
            let rect = NSRect(origin: point, size: size)
            return rect.minX >= visible.minX - 0.5
                && rect.maxX <= visible.maxX + 0.5
                && rect.minY >= visible.minY - 0.5
                && rect.maxY <= visible.maxY + 0.5
        }

        func missesHost(_ point: NSPoint) -> Bool {
            let rect = NSRect(origin: point, size: size).insetBy(dx: -1, dy: -1)
            return !rect.intersects(host.frame)
        }

        func yBeside() -> CGFloat {
            var y = host.frame.maxY - size.height
            y = min(y, visible.maxY - size.height)
            return max(y, visible.minY)
        }

        let right = NSPoint(x: host.frame.maxX + gap, y: yBeside())
        let left = NSPoint(x: host.frame.minX - gap - size.width, y: yBeside())
        var belowX = host.frame.minX
        belowX = min(max(belowX, visible.minX), visible.maxX - size.width)
        let below = NSPoint(x: belowX, y: host.frame.minY - gap - size.height)
        let above = NSPoint(x: belowX, y: host.frame.maxY + gap)

        if let origin = [right, left, below, above].first(where: { onScreen($0) && missesHost($0) }) {
            panel.setFrameOrigin(origin)
            return
        }

        let rightRoom = visible.maxX - (host.frame.maxX + gap)
        let leftRoom = (host.frame.minX - gap) - visible.minX
        var fallback = rightRoom >= leftRoom ? right : left
        fallback.x = min(max(fallback.x, visible.minX), max(visible.minX, visible.maxX - size.width))
        fallback.y = min(max(fallback.y, visible.minY), max(visible.minY, visible.maxY - size.height))
        panel.setFrameOrigin(fallback)
    }

    private func configureEditorChrome() {
        let editing = mode == .editor
        submitButton?.isHidden = !editing
        if let table,
           let keepCol = table.tableColumns.first(where: { $0.identifier.rawValue == "keep" })
        {
            keepCol.isHidden = !editing
        }
    }

    @objc private func searchChanged() {
        reloadRows(selectCurrent: false)
    }

    @objc private func submitKeepers() {
        do {
            let count = try MilkDropPresetCatalog.saveKeepers(pendingKeepers)
            statusLabel?.stringValue = "Saved \(count) keeper\(count == 1 ? "" : "s")"
        } catch {
            statusLabel?.stringValue = error.localizedDescription
        }
    }

    @objc private func keepCheckboxToggled(_ sender: NSButton) {
        let row = sender.tag
        guard rows.indices.contains(row), case .milkDrop(let entry) = rows[row] else { return }
        if sender.state == .on {
            if pendingKeepers[entry.path] == nil {
                let used = Set(pendingKeepers.values)
                pendingKeepers[entry.path] = MilkDropPresetCatalog.nextDisplayName(used: used)
            }
        } else {
            pendingKeepers.removeValue(forKey: entry.path)
        }
        updateStatusLine()
    }

    @objc private func showCredits() {
        creditsPanel?.close()
        creditsPanel = nil

        let inset: CGFloat = 14
        let buttonReserve: CGFloat = 44
        let contentWidth: CGFloat = 360
        let copy = """
        These presets are drawn from Cream of the Crop, a community collection of MilkDrop authors and mashup artists working on ProjectM visualizations

        The Bananas thank every creator listed in that project. If there is any issue, please contact us using the chat feature.
        """
        let textWidth = contentWidth - inset * 2
        let measured = (copy as NSString).boundingRect(
            with: NSSize(width: textWidth, height: 10_000),
            options: [.usesLineFragmentOrigin, .usesFontLeading],
            attributes: [.font: ClassicTypography.charcoal(ofSize: 12)]
        )
        let contentHeight = ceil(measured.height) + 12 + buttonReserve + 8

        let toast = ClassicWindow(
            title: "Credits",
            contentSize: NSSize(width: contentWidth, height: contentHeight)
        )
        toast.isUserResizable = false
        toast.isReleasedWhenClosed = false
        toast.delegate = self
        toast.appearance = NSAppearance(named: .aqua)

        let body = toast.bodyView
        ClassicLayout.paintWindowBackground(body)

        let text = NSTextField(wrappingLabelWithString: copy)
        text.font = ClassicTypography.charcoal(ofSize: 12)
        text.textColor = .black
        text.maximumNumberOfLines = 0
        text.lineBreakMode = .byWordWrapping
        text.setContentHuggingPriority(.defaultLow, for: .horizontal)
        text.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        text.translatesAutoresizingMaskIntoConstraints = false

        let link = ClassicButton(title: "Open on GitHub")
        link.target = self
        link.action = #selector(openCreditsLink)
        link.translatesAutoresizingMaskIntoConstraints = false

        body.addSubview(text)
        body.addSubview(link)
        NSLayoutConstraint.activate([
            text.leadingAnchor.constraint(equalTo: body.leadingAnchor, constant: inset),
            text.trailingAnchor.constraint(equalTo: body.trailingAnchor, constant: -inset),
            text.topAnchor.constraint(equalTo: body.topAnchor, constant: 12),
            text.bottomAnchor.constraint(equalTo: link.topAnchor, constant: -10),

            link.trailingAnchor.constraint(equalTo: body.trailingAnchor, constant: -inset),
            link.bottomAnchor.constraint(equalTo: body.bottomAnchor, constant: -12),
        ])

        if let host = window {
            let origin = NSPoint(
                x: host.frame.midX - toast.frame.width / 2,
                y: host.frame.midY - toast.frame.height / 2
            )
            toast.setFrameOrigin(origin)
        } else {
            toast.center()
        }
        creditsPanel = toast
        toast.makeKeyAndOrderFront(nil)
    }

    @objc private func openCreditsLink() {
        NSWorkspace.shared.open(Self.creditsURL)
    }

    func controlTextDidChange(_ obj: Notification) {
        reloadRows(selectCurrent: false)
    }

    private func rebuildCatalog() {
        let milkEntries: [MilkDropPresetEntry]
        switch mode {
        case .player:
            milkEntries = MilkDropPresetCatalog.keeperEntries()
        case .editor:
            milkEntries = MilkDropPresetCatalog.allEntries()
        }
        // MilkDrop first, Metal last.
        var items = milkEntries.map { VisualizerBrowserItem.milkDrop($0) }
        items.append(contentsOf: VisualizerEffect.availableCases.map { .metal($0) })
        allItems = items
    }

    private func reloadRows(selectCurrent: Bool) {
        let query = searchField?.stringValue ?? ""
        let needle = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()

        rows = allItems.filter { item in
            if needle.isEmpty { return true }
            return item.searchText.contains(needle)
        }

        ignoreSelectionChange = true
        table?.reloadData()
        ignoreSelectionChange = false

        updateStatusLine()

        if selectCurrent, let currentIdentity,
           let index = rows.firstIndex(where: { $0.identity == currentIdentity })
        {
            ignoreSelectionChange = true
            table?.selectRowIndexes(IndexSet(integer: index), byExtendingSelection: false)
            table?.scrollRowToVisible(index)
            ignoreSelectionChange = false
        }
    }

    private func updateStatusLine() {
        let total = allItems.count
        let shown = rows.count
        let filterPart: String
        if shown == total {
            filterPart = "\(total) presets"
        } else {
            filterPart = "\(shown) of \(total)"
        }
        if mode == .editor {
            let kept = pendingKeepers.count
            statusLabel?.stringValue = "\(filterPart) · \(kept) marked to keep"
        } else {
            statusLabel?.stringValue = filterPart
        }
    }

    private func applySelection(at row: Int) {
        guard rows.indices.contains(row) else { return }
        let item = rows[row]
        currentIdentity = item.identity

        switch item {
        case .metal:
            updateStatusLine()
            onPick?(item)
        case .milkDrop(let entry):
            loadGeneration += 1
            let generation = loadGeneration
            statusLabel?.stringValue = "Loading…"
            Task { @MainActor in
                do {
                    _ = try await MilkDropPresetCatalog.resolveFile(for: entry.path)
                    guard generation == loadGeneration else { return }
                    onPick?(item)
                    updateStatusLine()
                } catch {
                    guard generation == loadGeneration else { return }
                    statusLabel?.stringValue = error.localizedDescription
                }
            }
        }
    }

    @objc func closeWindow() {
        creditsPanel?.close()
        window?.close()
    }

    func windowWillClose(_ notification: Notification) {
        if (notification.object as? NSWindow) === creditsPanel {
            creditsPanel = nil
            return
        }
        guard (notification.object as? NSWindow) === window else { return }
        creditsPanel?.close()
        creditsPanel = nil
        window = nil
        searchField = nil
        table = nil
        statusLabel = nil
        submitButton = nil
        creditsButton = nil
    }

    func numberOfRows(in tableView: NSTableView) -> Int {
        rows.count
    }

    func tableViewSelectionDidChange(_ notification: Notification) {
        guard !ignoreSelectionChange else { return }
        let row = table?.selectedRow ?? -1
        applySelection(at: row)
    }

    func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView? {
        guard rows.indices.contains(row), let tableColumn else { return nil }
        let item = rows[row]
        let id = tableColumn.identifier

        if id.rawValue == "keep" {
            let cellId = NSUserInterfaceItemIdentifier("preset-keep")
            let cell = tableView.makeView(withIdentifier: cellId, owner: self) as? NSTableCellView ?? {
                let cell = NSTableCellView()
                cell.identifier = cellId
                let box = NSButton(checkboxWithTitle: "", target: nil, action: nil)
                box.translatesAutoresizingMaskIntoConstraints = false
                box.title = ""
                box.imagePosition = .imageOnly
                cell.addSubview(box)
                NSLayoutConstraint.activate([
                    box.centerXAnchor.constraint(equalTo: cell.centerXAnchor),
                    box.centerYAnchor.constraint(equalTo: cell.centerYAnchor),
                ])
                return cell
            }()
            let box = cell.subviews.compactMap { $0 as? NSButton }.first
            box?.target = self
            box?.action = #selector(keepCheckboxToggled(_:))
            box?.tag = row
            if case .milkDrop(let entry) = item {
                box?.isEnabled = true
                box?.state = pendingKeepers[entry.path] != nil ? .on : .off
            } else {
                box?.isEnabled = false
                box?.state = .off
            }
            return cell
        }

        let cellId = NSUserInterfaceItemIdentifier("preset-cell-name")
        let cell = tableView.makeView(withIdentifier: cellId, owner: self) as? NSTableCellView ?? {
            let cell = NSTableCellView()
            cell.identifier = cellId
            let field = NSTextField(labelWithString: "")
            field.translatesAutoresizingMaskIntoConstraints = false
            field.font = Self.listFont
            field.textColor = .black
            field.drawsBackground = false
            field.isBezeled = false
            field.lineBreakMode = .byTruncatingTail
            field.cell?.truncatesLastVisibleLine = true
            cell.addSubview(field)
            cell.textField = field
            NSLayoutConstraint.activate([
                field.leadingAnchor.constraint(equalTo: cell.leadingAnchor, constant: 4),
                field.trailingAnchor.constraint(equalTo: cell.trailingAnchor, constant: -4),
                field.centerYAnchor.constraint(equalTo: cell.centerYAnchor),
            ])
            return cell
        }()
        // Editor list shows CotC filename; player/keepers show friendly titles.
        if mode == .editor, case .milkDrop(let entry) = item {
            let raw = (entry.path as NSString).lastPathComponent
            cell.textField?.stringValue = raw.lowercased().hasSuffix(".milk")
                ? String(raw.dropLast(5))
                : raw
        } else {
            cell.textField?.stringValue = item.name
        }
        cell.textField?.font = Self.listFont
        cell.textField?.textColor = .black
        return cell
    }
}
