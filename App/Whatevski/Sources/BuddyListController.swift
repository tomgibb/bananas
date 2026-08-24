import AppKit
import ChatCore
import ClassicUI

final class BuddyListController: NSViewController, NSTableViewDataSource, NSTableViewDelegate {
    var onOpen: ((Buddy) -> Void)?

    private var buddies: [Buddy] = []
    private var appearance: Appearance
    private var showsStatus = false
    private let table = BuddyTableView()
    private var scroll: NSScrollView = NSScrollView()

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
    }

    func setShowsStatus(_ showsStatus: Bool) {
        self.showsStatus = showsStatus
        table.reloadData()
    }

    func applyAppearance(_ appearance: Appearance) {
        self.appearance = appearance
        rebuild()
        table.reloadData()
    }

    private func rebuild() {
        view.subviews.forEach { $0.removeFromSuperview() }

        let scrollView: NSScrollView
        if appearance == .classic {
            scrollView = ClassicScrollView()
        } else {
            let native = NSScrollView()
            native.borderType = .bezelBorder
            native.hasVerticalScroller = true
            native.autohidesScrollers = true
            native.translatesAutoresizingMaskIntoConstraints = false
            scrollView = native
        }
        scroll = scrollView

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
        table.allowsEmptySelection = false
        table.allowsMultipleSelection = false
        scrollView.documentView = table

        let pad: CGFloat = appearance == .classic ? 8 : 12
        let bottom: CGFloat = appearance == .classic ? 18 : 12
        view.addSubview(scrollView)
        NSLayoutConstraint.activate([
            scrollView.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: pad),
            scrollView.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -pad),
            scrollView.topAnchor.constraint(equalTo: view.topAnchor, constant: pad),
            scrollView.bottomAnchor.constraint(equalTo: view.bottomAnchor, constant: -bottom),
        ])
        configureStyle()
    }

    private func configureStyle() {
        if appearance == .classic {
            table.rowHeight = showsStatus ? 28 : ClassicMetrics.standard.rowHeight
            table.backgroundColor = ClassicColors.standard.controlBackground
            table.selectionHighlightStyle = .regular
        } else {
            table.rowHeight = showsStatus ? 36 : 24
            table.backgroundColor = .textBackgroundColor
            table.selectionHighlightStyle = .regular
        }
    }

    @objc private func openSelected() {
        let row = table.clickedRow >= 0 ? table.clickedRow : table.selectedRow
        guard buddies.indices.contains(row) else { return }
        onOpen?(buddies[row])
    }

    func numberOfRows(in tableView: NSTableView) -> Int {
        buddies.count
    }

    func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView? {
        let buddy = buddies[row]
        let selected = tableView.selectedRowIndexes.contains(row)
        let text = NSTextField(labelWithString: label(for: buddy))
        text.lineBreakMode = .byTruncatingTail
        if appearance == .classic {
            text.font = ClassicTypography.standard.body
            colorLabel(text, selected: selected)
        } else {
            text.font = NSFont.systemFont(ofSize: 13)
            text.textColor = .labelColor
        }
        let cell = NSTableCellView()
        cell.textField = text
        cell.addSubview(text)
        text.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            text.leadingAnchor.constraint(equalTo: cell.leadingAnchor, constant: 6),
            text.trailingAnchor.constraint(equalTo: cell.trailingAnchor, constant: -6),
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

    private func label(for buddy: Buddy) -> String {
        let mark: String
        switch buddy.presence {
        case .online: mark = "●"
        case .away, .idle, .busy: mark = "◐"
        case .offline: mark = "○"
        }
        let name = buddy.displayName.rawValue
        if showsStatus, !buddy.statusText.isEmpty {
            return "\(mark) \(name) — \(buddy.statusText)"
        }
        return "\(mark) \(name)"
    }
}

final class BuddyTableView: NSTableView {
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

