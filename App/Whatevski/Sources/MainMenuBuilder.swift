import AppKit
import ChatCore

enum MainMenuBuilder {
    static var currentItem: NSMenuItem?
    static var classicItem: NSMenuItem?
    static var statusItem: NSMenuItem?
    static var windowMenu: NSMenu?
    static var conversationSeparator: NSMenuItem?

    static func build(target: AppDelegate) -> NSMenu {
        let main = NSMenu()

        let appItem = NSMenuItem()
        let app = NSMenu()
        app.addItem(withTitle: "About Split", action: #selector(NSApplication.orderFrontStandardAboutPanel(_:)), keyEquivalent: "")
        app.addItem(NSMenuItem.separator())
        app.addItem(withTitle: "Settings…", action: nil, keyEquivalent: ",")
        app.addItem(NSMenuItem.separator())
        app.addItem(withTitle: "Sign Out…", action: nil, keyEquivalent: "")
        app.addItem(withTitle: "Quit Split", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        appItem.submenu = app
        main.addItem(appItem)

        addMenu(to: main, title: "File", items: [
            ("Close Window", #selector(NSWindow.performClose(_:)), "w"),
        ])

        addMenu(to: main, title: "Edit", items: [
            ("Undo", Selector(("undo:")), "z"),
            ("Redo", Selector(("redo:")), "Z"),
            (nil, nil, nil),
            ("Cut", #selector(NSText.cut(_:)), "x"),
            ("Copy", #selector(NSText.copy(_:)), "c"),
            ("Paste", #selector(NSText.paste(_:)), "v"),
            ("Select All", #selector(NSText.selectAll(_:)), "a"),
        ])

        let viewItem = NSMenuItem()
        let view = NSMenu(title: "View")
        let appearance = NSMenuItem(title: "Appearance", action: nil, keyEquivalent: "")
        let appearanceMenu = NSMenu(title: "Appearance")
        let current = NSMenuItem(title: "Current", action: #selector(AppDelegate.chooseCurrentAppearance(_:)), keyEquivalent: "")
        current.target = target
        current.state = .on
        let classic = NSMenuItem(title: "Classic", action: #selector(AppDelegate.chooseClassicAppearance(_:)), keyEquivalent: "")
        classic.target = target
        appearanceMenu.addItem(current)
        appearanceMenu.addItem(classic)
        appearance.submenu = appearanceMenu
        view.addItem(appearance)
        view.addItem(NSMenuItem.separator())
        view.addItem(withTitle: "Show Offline Friends", action: nil, keyEquivalent: "")
        view.addItem(withTitle: "Show Usernames", action: nil, keyEquivalent: "")
        let status = NSMenuItem(
            title: "Show Status Messages",
            action: #selector(AppDelegate.toggleStatusMessages(_:)),
            keyEquivalent: ""
        )
        status.target = target
        view.addItem(status)
        viewItem.submenu = view
        main.addItem(viewItem)
        currentItem = current
        classicItem = classic
        statusItem = status

        addMenu(to: main, title: "Friends", items: [
            ("Add Friend…", nil, "n"),
            ("Remove Friend…", nil, ""),
            ("Block…", nil, ""),
            (nil, nil, nil),
            ("Set My Status…", nil, ""),
            ("Set Away Message…", nil, ""),
            ("View Conversation History…", nil, ""),
        ])

        let windowItem = NSMenuItem()
        let window = NSMenu(title: "Window")
        let friends = NSMenuItem(title: "Friends", action: #selector(AppDelegate.showBuddyList(_:)), keyEquivalent: "1")
        friends.target = target
        window.addItem(friends)
        window.addItem(withTitle: "Minimize", action: #selector(NSWindow.performMiniaturize(_:)), keyEquivalent: "m")
        window.addItem(withTitle: "Zoom", action: #selector(NSWindow.performZoom(_:)), keyEquivalent: "")
        let separator = NSMenuItem.separator()
        window.addItem(separator)
        window.addItem(withTitle: "Bring All to Front", action: #selector(NSApplication.arrangeInFront(_:)), keyEquivalent: "")
        windowItem.submenu = window
        main.addItem(windowItem)
        windowMenu = window
        conversationSeparator = separator

        addMenu(to: main, title: "Help", items: [
            ("Split Help", nil, "?"),
            ("Keyboard Shortcuts", nil, ""),
        ])

        return main
    }

    static func syncAppearance(_ appearance: Appearance) {
        currentItem?.state = appearance == .current ? .on : .off
        classicItem?.state = appearance == .classic ? .on : .off
    }

    static func syncStatusMessages(_ on: Bool) {
        statusItem?.state = on ? .on : .off
    }

    static func setConversationItems(_ items: [(title: String, username: String)], target: AppDelegate) {
        guard let window = windowMenu, let separator = conversationSeparator else { return }
        window.items
            .filter { $0.action == #selector(AppDelegate.focusConversation(_:)) }
            .forEach { window.removeItem($0) }
        separator.isHidden = items.isEmpty
        var index = window.index(of: separator) + 1
        for item in items {
            let menuItem = NSMenuItem(
                title: item.title,
                action: #selector(AppDelegate.focusConversation(_:)),
                keyEquivalent: ""
            )
            menuItem.target = target
            menuItem.representedObject = item.username
            window.insertItem(menuItem, at: index)
            index += 1
        }
    }

    private static func addMenu(to main: NSMenu, title: String, items: [(String?, Selector?, String?)]) {
        let item = NSMenuItem()
        let menu = NSMenu(title: title)
        for entry in items {
            if entry.0 == nil {
                menu.addItem(NSMenuItem.separator())
            } else {
                menu.addItem(withTitle: entry.0!, action: entry.1, keyEquivalent: entry.2 ?? "")
            }
        }
        item.submenu = menu
        main.addItem(item)
    }
}
