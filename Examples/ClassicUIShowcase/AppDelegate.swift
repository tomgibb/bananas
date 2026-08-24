import AppKit
import ClassicUI

final class AppDelegate: NSObject, NSApplicationDelegate {
    private var windows: [ClassicWindowController] = []
    private var tableData = ShowcaseListData()

    func applicationWillFinishLaunching(_ notification: Notification) {
        NSApp.mainMenu = ShowcaseMenuBuilder.build()
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.regular)
        openInspectionWindows()
        NSApp.activate(ignoringOtherApps: true)
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        true
    }

    private func openInspectionWindows() {
        let primary = makeWindow(
            title: "ClassicUI",
            origin: NSPoint(x: 120, y: 220),
            includeList: true
        )
        let secondary = makeWindow(
            title: "Untitled",
            origin: NSPoint(x: 560, y: 180),
            includeList: false
        )
        windows = [primary, secondary]
        secondary.showWindow(nil)
        primary.showWindow(nil)
        primary.window?.makeKeyAndOrderFront(nil)
    }

    private func makeWindow(title: String, origin: NSPoint, includeList: Bool) -> ClassicWindowController {
        let controller = ClassicWindowController(
            title: title,
            contentSize: NSSize(width: 380, height: includeList ? 360 : 210)
        )
        controller.window?.setFrameOrigin(origin)
        fillBody(controller, includeList: includeList)
        return controller
    }

    private func fillBody(_ controller: ClassicWindowController, includeList: Bool) {
        let body = controller.bodyView
        let metrics = ClassicMetrics.standard

        let nameLabel = staticLabel("Name:")
        let nameField = ClassicTextField(placeholder: "")
        nameField.stringValue = includeList ? "Adam" : ""

        let statusLabel = staticLabel("Status:")
        let statusField = ClassicTextField(placeholder: "")
        statusField.stringValue = includeList ? "gone to get hamburgers" : ""

        let disabledField = ClassicTextField(placeholder: "")
        disabledField.stringValue = "Disabled"
        disabledField.isEnabled = false
        let disabledLabel = staticLabel("Idle:")

        let cancel = ClassicButton(title: "Cancel")
        let ok = ClassicButton(title: "OK", keyEquivalent: "\r")
        let disabled = ClassicButton(title: "Disabled")
        disabled.isEnabled = false
        controller.classicWindow.defaultButtonCell = ok.cell as? NSButtonCell

        nameLabel.translatesAutoresizingMaskIntoConstraints = false
        nameField.translatesAutoresizingMaskIntoConstraints = false
        statusLabel.translatesAutoresizingMaskIntoConstraints = false
        statusField.translatesAutoresizingMaskIntoConstraints = false
        disabledLabel.translatesAutoresizingMaskIntoConstraints = false
        disabledField.translatesAutoresizingMaskIntoConstraints = false
        cancel.translatesAutoresizingMaskIntoConstraints = false
        ok.translatesAutoresizingMaskIntoConstraints = false
        disabled.translatesAutoresizingMaskIntoConstraints = false

        body.addSubview(nameLabel)
        body.addSubview(nameField)
        body.addSubview(statusLabel)
        body.addSubview(statusField)
        body.addSubview(disabledLabel)
        body.addSubview(disabledField)
        body.addSubview(disabled)
        body.addSubview(cancel)
        body.addSubview(ok)

        let labelWidth: CGFloat = 56
        let pad = metrics.spacingMedium

        var constraints: [NSLayoutConstraint] = [
            nameLabel.leadingAnchor.constraint(equalTo: body.leadingAnchor, constant: pad),
            nameLabel.topAnchor.constraint(equalTo: body.topAnchor, constant: pad),
            nameLabel.widthAnchor.constraint(equalToConstant: labelWidth),
            nameLabel.centerYAnchor.constraint(equalTo: nameField.centerYAnchor),

            nameField.leadingAnchor.constraint(equalTo: nameLabel.trailingAnchor, constant: metrics.spacingSmall),
            nameField.trailingAnchor.constraint(equalTo: body.trailingAnchor, constant: -pad),
            nameField.topAnchor.constraint(equalTo: body.topAnchor, constant: pad),

            statusLabel.leadingAnchor.constraint(equalTo: nameLabel.leadingAnchor),
            statusLabel.widthAnchor.constraint(equalToConstant: labelWidth),
            statusLabel.centerYAnchor.constraint(equalTo: statusField.centerYAnchor),

            statusField.leadingAnchor.constraint(equalTo: nameField.leadingAnchor),
            statusField.trailingAnchor.constraint(equalTo: nameField.trailingAnchor),
            statusField.topAnchor.constraint(equalTo: nameField.bottomAnchor, constant: metrics.spacingSmall),

            disabledLabel.leadingAnchor.constraint(equalTo: nameLabel.leadingAnchor),
            disabledLabel.widthAnchor.constraint(equalToConstant: labelWidth),
            disabledLabel.centerYAnchor.constraint(equalTo: disabledField.centerYAnchor),

            disabledField.leadingAnchor.constraint(equalTo: nameField.leadingAnchor),
            disabledField.trailingAnchor.constraint(equalTo: nameField.trailingAnchor),
            disabledField.topAnchor.constraint(equalTo: statusField.bottomAnchor, constant: metrics.spacingSmall),
        ]

        if includeList {
            let listLabel = staticLabel("List:")
            let scroll = ClassicScrollView()
            let table = NSTableView()
            let column = NSTableColumn(identifier: NSUserInterfaceItemIdentifier("name"))
            column.title = "Name"
            table.addTableColumn(column)
            table.headerView = nil
            table.rowHeight = metrics.rowHeight
            table.backgroundColor = ClassicColors.standard.controlBackground
            table.selectionHighlightStyle = .regular
            table.delegate = tableData
            table.dataSource = tableData
            table.allowsEmptySelection = false
            scroll.documentView = table
            table.selectRowIndexes(IndexSet(integer: 0), byExtendingSelection: false)

            listLabel.translatesAutoresizingMaskIntoConstraints = false
            scroll.translatesAutoresizingMaskIntoConstraints = false
            body.addSubview(listLabel)
            body.addSubview(scroll)

            constraints.append(contentsOf: [
                listLabel.leadingAnchor.constraint(equalTo: nameLabel.leadingAnchor),
                listLabel.topAnchor.constraint(equalTo: disabledField.bottomAnchor, constant: metrics.spacingMedium),
                scroll.leadingAnchor.constraint(equalTo: nameLabel.leadingAnchor),
                scroll.trailingAnchor.constraint(equalTo: nameField.trailingAnchor),
                scroll.topAnchor.constraint(equalTo: listLabel.bottomAnchor, constant: 4),
                scroll.heightAnchor.constraint(equalToConstant: 96),
                ok.topAnchor.constraint(equalTo: scroll.bottomAnchor, constant: metrics.spacingMedium),
            ])
        } else {
            constraints.append(ok.topAnchor.constraint(equalTo: disabledField.bottomAnchor, constant: metrics.spacingMedium))
        }

        constraints.append(contentsOf: [
            ok.trailingAnchor.constraint(equalTo: nameField.trailingAnchor),
            ok.bottomAnchor.constraint(equalTo: body.bottomAnchor, constant: -pad),
            cancel.trailingAnchor.constraint(equalTo: ok.leadingAnchor, constant: -metrics.spacingSmall),
            cancel.centerYAnchor.constraint(equalTo: ok.centerYAnchor),
            disabled.trailingAnchor.constraint(equalTo: cancel.leadingAnchor, constant: -metrics.spacingSmall),
            disabled.centerYAnchor.constraint(equalTo: ok.centerYAnchor),
        ])

        NSLayoutConstraint.activate(constraints)
    }

    private func staticLabel(_ text: String) -> NSTextField {
        let field = NSTextField(labelWithString: text)
        field.font = ClassicTypography.standard.body
        field.textColor = ClassicColors.standard.bodyText
        field.drawsBackground = false
        field.isBezeled = false
        return field
    }
}

final class ShowcaseListData: NSObject, NSTableViewDataSource, NSTableViewDelegate {
    let rows = ["Adam", "Greg", "Mike", "Sarah"]

    func numberOfRows(in tableView: NSTableView) -> Int {
        rows.count
    }

    func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView? {
        let text = NSTextField(labelWithString: rows[row])
        text.font = ClassicTypography.standard.body
        text.drawsBackground = false
        text.isBezeled = false
        text.lineBreakMode = .byTruncatingTail
        let cell = NSTableCellView()
        cell.textField = text
        cell.addSubview(text)
        text.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            text.leadingAnchor.constraint(equalTo: cell.leadingAnchor, constant: 4),
            text.trailingAnchor.constraint(equalTo: cell.trailingAnchor, constant: -4),
            text.centerYAnchor.constraint(equalTo: cell.centerYAnchor),
        ])
        return cell
    }

    func tableView(_ tableView: NSTableView, rowViewForRow row: Int) -> NSTableRowView? {
        ClassicListRowView()
    }
}

enum ShowcaseMenuBuilder {
    static func build() -> NSMenu {
        let main = NSMenu()
        let appItem = NSMenuItem()
        main.addItem(appItem)
        let app = NSMenu()
        app.addItem(withTitle: "About ClassicUIShowcase", action: #selector(NSApplication.orderFrontStandardAboutPanel(_:)), keyEquivalent: "")
        app.addItem(NSMenuItem.separator())
        app.addItem(withTitle: "Quit ClassicUIShowcase", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        appItem.submenu = app

        let windowItem = NSMenuItem()
        windowItem.submenu = NSMenu(title: "Window")
        windowItem.submenu?.addItem(withTitle: "Minimize", action: #selector(NSWindow.performMiniaturize(_:)), keyEquivalent: "m")
        windowItem.submenu?.addItem(withTitle: "Zoom", action: #selector(NSWindow.performZoom(_:)), keyEquivalent: "")
        windowItem.submenu?.addItem(withTitle: "Collapse", action: #selector(ClassicWindow.toggleWindowShade), keyEquivalent: "")
        windowItem.submenu?.addItem(withTitle: "Bring All to Front", action: #selector(NSApplication.arrangeInFront(_:)), keyEquivalent: "")
        main.addItem(windowItem)
        return main
    }
}
