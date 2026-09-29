import AppKit
import AppPlugins
import ChatCore
import ClassicUI

final class BuddyListController: NSViewController, NSTableViewDataSource, NSTableViewDelegate {
    var onOpen: ((Buddy) -> Void)?
    var onRemove: ((Buddy) -> Void)?
    var onBlock: ((Buddy) -> Void)?
    var onSetPicture: (() -> Void)?
    var onSetStatus: (() -> Void)?
    var onSetAwayMessage: (() -> Void)?
    var onViewProfile: ((Buddy) -> Void)?
    var onViewMyPage: (() -> Void)?

    private var buddies: [Buddy] = []
    private var appearance: Appearance
    private var showsStatus = false
    private var showsOffline = true
    private var showsUsernames = false
    private var avatarProvider: ((Username) -> NSImage?)?
    private static let minVisibleFriends = 5
    private static let maxVisibleFriends = 10

    private let table = BuddyTableView()
    private var scroll: NSScrollView = NSScrollView()
    private var scrollHeightConstraint: NSLayoutConstraint?
    private var selfBar: SelfBarView?
    private var selfUsername: Username?
    private var selfDisplayName: DisplayName = .fallback
    private var selfPresence: Presence = .online
    private var selfStatusText = ""
    private var pluginPanels: [(id: String, title: String, content: NSViewController)] = []

    init(appearance: Appearance) {
        self.appearance = appearance
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func loadView() {
        view = NSView()
        rebuild()
    }

    func setBuddies(_ buddies: [Buddy]) {
        self.buddies = buddies
        table.reloadData()
        updateListHeight()
    }

    func setShowsStatus(_ showsStatus: Bool) {
        self.showsStatus = showsStatus
        configureStyle()
        table.reloadData()
        updateListHeight()
    }

    func setShowsOffline(_ showsOffline: Bool) {
        self.showsOffline = showsOffline
        table.reloadData()
        updateListHeight()
    }

    func setShowsUsernames(_ showsUsernames: Bool) {
        self.showsUsernames = showsUsernames
        table.reloadData()
    }

    func applyAppearance(_ appearance: Appearance) {
        self.appearance = appearance
        rebuild()
        table.reloadData()
    }

    func setAvatarProvider(_ provider: @escaping (Username) -> NSImage?) {
        avatarProvider = provider
        table.reloadData()
        refreshSelfBar()
    }

    func reloadAvatars() {
        table.reloadData()
        refreshSelfBar()
    }

    func setSelf(
        username: Username,
        displayName: DisplayName,
        presence: Presence,
        statusText: String
    ) {
        selfUsername = username
        selfDisplayName = displayName
        selfPresence = presence
        selfStatusText = statusText
        refreshSelfBar()
    }

    func setPluginPanels(_ panels: [(id: String, title: String, content: NSViewController)]) {
        pluginPanels = panels
        rebuild()
        table.reloadData()
    }

    private func rebuild() {
        for panel in pluginPanels where panel.content.parent === self {
            panel.content.view.removeFromSuperview()
            panel.content.removeFromParent()
        }
        view.subviews.forEach { $0.removeFromSuperview() }

        let scrollView: NSScrollView
        if appearance == .classic {
            let classic = ClassicScrollView()
            // Buddy list: skip the default well contentInsets so rows sit tighter.
            classic.contentInsets = NSEdgeInsets(top: 1, left: 1, bottom: 1, right: 1)
            scrollView = classic
        } else {
            let native = NSScrollView()
            native.borderType = .lineBorder
            native.hasVerticalScroller = true
            native.autohidesScrollers = true
            native.translatesAutoresizingMaskIntoConstraints = false
            native.automaticallyAdjustsContentInsets = false
            native.contentInsets = .init(top: 0, left: 0, bottom: 0, right: 0)
            scrollView = native
        }
        scroll = scrollView
        // Min viewport for clamp(visible, 5, 10) rows; extra window height lands here
        // (not in plugin panels), so closing playlist does not leave a hole.
        scrollView.setContentHuggingPriority(.defaultLow, for: .vertical)
        scrollView.setContentCompressionResistancePriority(.defaultHigh, for: .vertical)

        if table.tableColumns.isEmpty {
            let column = NSTableColumn(identifier: NSUserInterfaceItemIdentifier("buddy"))
            column.title = "Buddy"
            table.addTableColumn(column)
        }
        table.headerView = nil
        table.delegate = self
        table.dataSource = self
        table.target = self
        table.doubleAction = #selector(openSelected)
        table.allowsEmptySelection = true
        table.allowsMultipleSelection = false
        table.menu = makeContextMenu()
        if #available(macOS 11.0, *) {
            table.style = .fullWidth
        }
        table.intercellSpacing = NSSize(width: 0, height: 0)
        scrollView.documentView = table

        let listPadTop: CGFloat = 3
        let listPadLeading: CGFloat = 3
        let pad: CGFloat = appearance == .classic ? ClassicMetrics.standard.contentInset : 12
        let bar = SelfBarView()
        bar.onPicture = { [weak self] in self?.onSetPicture?() }
        bar.onStatus = { [weak self] in self?.onSetStatus?() }
        bar.onAwayMessage = { [weak self] in self?.onSetAwayMessage?() }
        bar.onViewMyPage = { [weak self] in self?.onViewMyPage?() }
        bar.translatesAutoresizingMaskIntoConstraints = false
        selfBar = bar

        let separator: NSView
        if appearance == .classic {
            separator = ClassicSeparator()
        } else {
            let line = NSBox()
            line.boxType = .separator
            line.translatesAutoresizingMaskIntoConstraints = false
            separator = line
        }

        view.addSubview(scrollView)
        view.addSubview(separator)
        view.addSubview(bar)

        let heightConstraint = scrollView.heightAnchor.constraint(
            greaterThanOrEqualToConstant: listViewportHeight()
        )
        scrollHeightConstraint = heightConstraint

        var constraints: [NSLayoutConstraint] = [
            scrollView.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: listPadLeading),
            scrollView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            scrollView.topAnchor.constraint(equalTo: view.topAnchor, constant: listPadTop),
            heightConstraint,
            separator.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: listPadLeading),
            separator.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            separator.topAnchor.constraint(equalTo: scrollView.bottomAnchor, constant: ClassicMetrics.standard.spacingSmall),
            bar.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: listPadLeading),
            bar.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -listPadLeading),
            bar.topAnchor.constraint(equalTo: separator.bottomAnchor, constant: ClassicMetrics.standard.spacingSmall),
            bar.heightAnchor.constraint(equalToConstant: 44),
        ]

        var anchorBelowBar: NSLayoutYAxisAnchor = bar.bottomAnchor
        if !pluginPanels.isEmpty {
            let pluginStack = NSStackView()
            pluginStack.orientation = .vertical
            pluginStack.alignment = .leading
            pluginStack.spacing = ClassicMetrics.standard.spacingSmall
            pluginStack.translatesAutoresizingMaskIntoConstraints = false
            // Hug natural plugin height so leftover window space goes to the buddy list.
            pluginStack.setContentHuggingPriority(.required, for: .vertical)
            pluginStack.setContentCompressionResistancePriority(.required, for: .vertical)

            for panel in pluginPanels {
                let section = makePluginSection(title: panel.title, content: panel.content, pad: listPadLeading)
                pluginStack.addArrangedSubview(section)
                section.widthAnchor.constraint(equalTo: pluginStack.widthAnchor).isActive = true
            }

            let pluginSeparator: NSView
            if appearance == .classic {
                pluginSeparator = ClassicSeparator()
            } else {
                let line = NSBox()
                line.boxType = .separator
                line.translatesAutoresizingMaskIntoConstraints = false
                pluginSeparator = line
            }

            view.addSubview(pluginSeparator)
            view.addSubview(pluginStack)
            constraints.append(contentsOf: [
                pluginSeparator.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: listPadLeading),
                pluginSeparator.trailingAnchor.constraint(equalTo: view.trailingAnchor),
                pluginSeparator.topAnchor.constraint(
                    equalTo: bar.bottomAnchor,
                    constant: ClassicMetrics.standard.spacingSmall
                ),
                pluginStack.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: listPadLeading),
                pluginStack.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -listPadLeading),
                pluginStack.topAnchor.constraint(
                    equalTo: pluginSeparator.bottomAnchor,
                    constant: ClassicMetrics.standard.spacingSmall
                ),
            ])
            anchorBelowBar = pluginStack.bottomAnchor
        }

        constraints.append(anchorBelowBar.constraint(equalTo: view.bottomAnchor, constant: -pad))
        NSLayoutConstraint.activate(constraints)
        configureStyle()
        refreshSelfBar()
        updateListHeight()
    }

    private func preferredVisibleRowCount() -> Int {
        min(Self.maxVisibleFriends, max(Self.minVisibleFriends, visibleBuddies.count))
    }

    private func listViewportHeight() -> CGFloat {
        let rows = CGFloat(preferredVisibleRowCount())
        let inset: CGFloat = appearance == .classic ? 2 : 0
        return rows * table.rowHeight + inset
    }

    private func updateListHeight() {
        configureStyle()
        let height = listViewportHeight()
        if scrollHeightConstraint?.constant != height {
            scrollHeightConstraint?.constant = height
        }
        fitWindow(allowShrink: true)
    }

    func preferredContentSize() -> NSSize {
        view.layoutSubtreeIfNeeded()
        let windowWidth = view.window?.frame.width ?? 0
        let width = windowWidth > 0 ? windowWidth : AppPreferences.friendsContentWidth
        let height = max(ceil(view.fittingSize.height), 1)
        return NSSize(width: width, height: height)
    }

    /// Re-fit Friends after a plugin changes height. Grows only — never shrinks the
    /// window from the bottom (closing playlist yields space to the buddy list).
    func fitContent() {
        fitWindow(allowShrink: false)
    }

    private func fitWindow(allowShrink: Bool) {
        guard let window = view.window,
              let controller = window.windowController as? AppWindowController else { return }
        let preferred = preferredContentSize()
        let currentHeight = view.bounds.height
        if preferred.height > currentHeight + 1 {
            controller.setBodySize(preferred)
            return
        }
        if allowShrink, preferred.height < currentHeight - 1 {
            controller.setBodySize(preferred)
        }
    }

    private func makePluginSection(title: String, content: NSViewController, pad: CGFloat) -> NSView {
        _ = pad
        if content.parent !== self {
            addChild(content)
        }
        if let controlling = content as? PluginContentControlling {
            controlling.applyAppearance(appearance)
        }

        content.view.translatesAutoresizingMaskIntoConstraints = false
        content.view.setContentHuggingPriority(.required, for: .vertical)
        content.view.setContentCompressionResistancePriority(.required, for: .vertical)

        // Empty title = no section caption (e.g. MP3s player — BananaApps menu keeps the name).
        var arranged: [NSView] = []
        if !title.isEmpty {
            let caption: NSTextField
            if appearance == .classic {
                caption = ClassicLayout.label(title)
            } else {
                let field = NSTextField(labelWithString: title)
                field.font = .systemFont(ofSize: 11, weight: .medium)
                field.textColor = .secondaryLabelColor
                field.translatesAutoresizingMaskIntoConstraints = false
                caption = field
            }
            arranged.append(caption)
        }
        arranged.append(content.view)

        let stack = NSStackView(views: arranged)
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = ClassicMetrics.standard.labelSpacing
        stack.translatesAutoresizingMaskIntoConstraints = false
        stack.setContentHuggingPriority(.defaultHigh, for: .vertical)
        stack.setContentCompressionResistancePriority(.defaultHigh, for: .vertical)
        content.view.widthAnchor.constraint(equalTo: stack.widthAnchor).isActive = true
        return stack
    }

    private func refreshSelfBar() {
        guard let bar = selfBar, let username = selfUsername else { return }
        bar.applyAppearance(appearance)
        bar.setInfo(
            username: username,
            displayName: selfDisplayName,
            presence: selfPresence,
            statusText: selfStatusText,
            image: avatarProvider?(username)
        )
    }

    private func configureStyle() {
        if appearance == .classic {
            table.rowHeight = showsStatus
                ? ClassicMetrics.standard.listRowHeightWithStatus
                : ClassicMetrics.standard.listRowHeight
            table.backgroundColor = ClassicColors.standard.controlBackground
            table.selectionHighlightStyle = .regular
        } else {
            table.rowHeight = showsStatus ? 40 : 28
            table.backgroundColor = .textBackgroundColor
            table.selectionHighlightStyle = .regular
        }
        scrollHeightConstraint?.constant = listViewportHeight()
    }

    func selectedBuddy() -> Buddy? {
        let row = table.selectedRow
        guard visibleBuddies.indices.contains(row) else { return nil }
        return visibleBuddies[row]
    }

    private func makeContextMenu() -> NSMenu {
        let menu = NSMenu()
        menu.autoenablesItems = false
        menu.delegate = self
        return menu
    }

    @objc private func openSelected() {
        let row = table.clickedRow >= 0 ? table.clickedRow : table.selectedRow
        guard visibleBuddies.indices.contains(row) else { return }
        onOpen?(visibleBuddies[row])
    }

    func numberOfRows(in tableView: NSTableView) -> Int {
        visibleBuddies.count
    }

    func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView? {
        let buddy = visibleBuddies[row]
        let selected = tableView.selectedRowIndexes.contains(row)
        let text: NSTextField
        if appearance == .classic {
            let label = ClassicLabel(label(for: buddy))
            label.lineBreakMode = .byTruncatingTail
            label.usesSingleLineMode = true
            label.font = ClassicTypography.charcoal(ofSize: ClassicTypeTuning.listSize)
            label.letterSpacing = ClassicTypeTuning.listTracking
            colorLabel(label, selected: selected)
            text = label
        } else {
            let label = NSTextField(labelWithString: label(for: buddy))
            label.lineBreakMode = .byTruncatingTail
            label.font = NSFont.systemFont(ofSize: 13)
            label.textColor = .labelColor
            text = label
        }
        let avatar = AvatarView()
        avatar.image = avatarProvider?(buddy.username)
        avatar.initials = buddy.displayName.rawValue
        avatar.classic = appearance == .classic
        avatar.translatesAutoresizingMaskIntoConstraints = false

        let cell = NSTableCellView()
        cell.textField = text
        cell.addSubview(avatar)
        cell.addSubview(text)
        text.translatesAutoresizingMaskIntoConstraints = false
        let avatarSize: CGFloat = 16
        NSLayoutConstraint.activate([
            avatar.leadingAnchor.constraint(equalTo: cell.leadingAnchor, constant: 4),
            avatar.centerYAnchor.constraint(equalTo: cell.centerYAnchor),
            avatar.widthAnchor.constraint(equalToConstant: avatarSize),
            avatar.heightAnchor.constraint(equalToConstant: avatarSize),
            text.leadingAnchor.constraint(equalTo: avatar.trailingAnchor, constant: ClassicMetrics.standard.spacingSmall),
            text.trailingAnchor.constraint(equalTo: cell.trailingAnchor, constant: -ClassicMetrics.standard.spacingSmall),
            text.centerYAnchor.constraint(equalTo: cell.centerYAnchor),
        ])
        return cell
    }

    func tableView(_ tableView: NSTableView, rowViewForRow row: Int) -> NSTableRowView? {
        appearance == .classic ? ClassicListRowView() : NSTableRowView()
    }

    func tableViewSelectionDidChange(_ notification: Notification) {
        table.enumerateAvailableRowViews { rowView, _ in
            guard let cell = rowView.view(atColumn: 0) as? NSTableCellView else { return }
            colorLabel(cell.textField, selected: rowView.isSelected)
        }
    }

    private func colorLabel(_ field: NSTextField?, selected: Bool) {
        guard appearance == .classic else { return }
        field?.textColor = selected
            ? ClassicColors.standard.selectedText
            : ClassicColors.standard.bodyText
    }

    private var visibleBuddies: [Buddy] {
        showsOffline ? buddies : buddies.filter { $0.presence != .offline }
    }

    private func label(for buddy: Buddy) -> String {
        let mark: String
        switch buddy.presence {
        case .online: mark = "●"
        case .away, .idle, .busy: mark = "◐"
        case .offline: mark = "○"
        }
        var name = DisplayName.strippingHost(buddy.displayName.rawValue)
        if name.isEmpty {
            name = buddy.username.rawValue
        }
        if showsUsernames, name.caseInsensitiveCompare(buddy.username.rawValue) != .orderedSame {
            name += " (\(buddy.username.rawValue))"
        }
        if showsStatus, !buddy.statusText.isEmpty {
            return "\(mark) \(name) — \(buddy.statusText)"
        }
        return "\(mark) \(name)"
    }
}

final class BuddyTableView: NSTableView {
    override func menu(for event: NSEvent) -> NSMenu? {
        let row = row(at: convert(event.locationInWindow, from: nil))
        if row >= 0 {
            selectRowIndexes(IndexSet(integer: row), byExtendingSelection: false)
        }
        return super.menu(for: event)
    }

    override func keyDown(with event: NSEvent) {
        if event.charactersIgnoringModifiers == "\r" {
            if let action = doubleAction {
                _ = sendAction(action, to: target)
            }
            return
        }
        super.keyDown(with: event)
    }
}

extension BuddyListController: NSMenuDelegate {
    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        guard selectedBuddy() != nil else { return }
        menu.addItem(withTitle: "Send Message", action: #selector(openSelected), keyEquivalent: "")
        menu.addItem(withTitle: "View Profile…", action: #selector(viewSelectedProfile), keyEquivalent: "")
        menu.addItem(withTitle: "Remove Friend…", action: #selector(removeSelected), keyEquivalent: "")
        menu.addItem(withTitle: "Block…", action: #selector(blockSelected), keyEquivalent: "")
        for item in menu.items {
            item.target = self
            item.isEnabled = true
        }
    }

    @objc private func viewSelectedProfile() {
        guard let buddy = selectedBuddy() else { return }
        onViewProfile?(buddy)
    }

    @objc private func removeSelected() {
        guard let buddy = selectedBuddy() else { return }
        onRemove?(buddy)
    }

    @objc private func blockSelected() {
        guard let buddy = selectedBuddy() else { return }
        onBlock?(buddy)
    }
}

final class SelfBarView: NSView {
    var onPicture: (() -> Void)?
    var onStatus: (() -> Void)?
    var onAwayMessage: (() -> Void)?
    var onViewMyPage: (() -> Void)?

    private var look: Appearance = .classic
    private let avatar = AvatarView()
    private let nameField = ClassicLabel("")
    private let statusField = ClassicLabel("")

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = false
        avatar.translatesAutoresizingMaskIntoConstraints = false
        nameField.lineBreakMode = .byTruncatingTail
        nameField.translatesAutoresizingMaskIntoConstraints = false
        statusField.lineBreakMode = .byTruncatingTail
        statusField.translatesAutoresizingMaskIntoConstraints = false
        addSubview(avatar)
        addSubview(nameField)
        addSubview(statusField)
        NSLayoutConstraint.activate([
            avatar.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 2),
            avatar.centerYAnchor.constraint(equalTo: centerYAnchor),
            avatar.widthAnchor.constraint(equalToConstant: 32),
            avatar.heightAnchor.constraint(equalToConstant: 32),
            nameField.leadingAnchor.constraint(equalTo: avatar.trailingAnchor, constant: 8),
            nameField.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -2),
            nameField.topAnchor.constraint(equalTo: topAnchor, constant: 4),
            statusField.leadingAnchor.constraint(equalTo: nameField.leadingAnchor),
            statusField.trailingAnchor.constraint(equalTo: nameField.trailingAnchor),
            statusField.topAnchor.constraint(equalTo: nameField.bottomAnchor, constant: 1),
        ])
        toolTip = "Click your picture to change it. Click your status to change it."
        menu = makeMenu()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override var isFlipped: Bool { true }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool {
        true
    }

    func applyAppearance(_ appearance: Appearance) {
        self.look = appearance
        avatar.classic = appearance == .classic
        if appearance == .classic {
            nameField.usesCrispText = false
            statusField.usesCrispText = false
            nameField.font = ClassicTypography.charcoal(ofSize: ClassicTypeTuning.listSize)
            nameField.letterSpacing = ClassicTypeTuning.listTracking
            nameField.textColor = ClassicColors.standard.bodyText
            statusField.font = ClassicTypography.charcoal(ofSize: ClassicTypeTuning.listSize - 2)
            statusField.letterSpacing = ClassicTypeTuning.listTracking
            statusField.textColor = ClassicColors.standard.bodyText
            layer?.backgroundColor = nil
        } else {
            nameField.usesCrispText = false
            statusField.usesCrispText = false
            nameField.font = NSFont.systemFont(ofSize: 12, weight: .medium)
            nameField.textColor = .labelColor
            statusField.font = NSFont.systemFont(ofSize: 11)
            statusField.textColor = .secondaryLabelColor
            layer?.backgroundColor = nil
        }
        needsDisplay = true
    }

    func setInfo(
        username: Username,
        displayName: DisplayName,
        presence: Presence,
        statusText: String,
        image: NSImage?
    ) {
        var name = DisplayName.strippingHost(displayName.rawValue)
        if name.isEmpty {
            name = username.rawValue
        }
        nameField.stringValue = name
        let mark: String
        let title: String
        switch presence {
        case .online:
            mark = "●"
            title = "Online"
        case .away:
            mark = "◐"
            title = "Away"
        case .idle:
            mark = "◐"
            title = "Idle"
        case .busy:
            mark = "◐"
            title = "Busy"
        case .offline:
            mark = "○"
            title = "Offline"
        }
        let trimmed = statusText.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty {
            statusField.stringValue = "\(mark) \(title)"
        } else {
            statusField.stringValue = "\(mark) \(title) — \(trimmed)"
        }
        avatar.image = image
        avatar.initials = name
        avatar.classic = look == .classic
    }

    override func mouseDown(with event: NSEvent) {
        let point = convert(event.locationInWindow, from: nil)
        if avatar.frame.contains(point) {
            onPicture?()
        } else {
            onStatus?()
        }
    }

    override func menu(for event: NSEvent) -> NSMenu? {
        menu
    }

    private func makeMenu() -> NSMenu {
        let menu = NSMenu()
        menu.addItem(withTitle: "View My Page…", action: #selector(chooseViewMyPage), keyEquivalent: "")
        menu.addItem(withTitle: "Set My Picture…", action: #selector(choosePicture), keyEquivalent: "")
        menu.addItem(withTitle: "Set My Status…", action: #selector(chooseStatus), keyEquivalent: "")
        menu.addItem(withTitle: "Set Away Message…", action: #selector(chooseAwayMessage), keyEquivalent: "")
        for item in menu.items {
            item.target = self
        }
        return menu
    }

    @objc private func chooseViewMyPage() {
        onViewMyPage?()
    }

    @objc private func choosePicture() {
        onPicture?()
    }

    @objc private func chooseStatus() {
        onStatus?()
    }

    @objc private func chooseAwayMessage() {
        onAwayMessage?()
    }
}

