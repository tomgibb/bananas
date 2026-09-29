import AppKit
import ChatCore

enum MainMenuBuilder {
    static var currentItem: NSMenuItem?
    static var classicItem: NSMenuItem?
    static var statusItem: NSMenuItem?
    static var offlineItem: NSMenuItem?
    static var usernamesItem: NSMenuItem?
    static var windowMenu: NSMenu?
    static var conversationSeparator: NSMenuItem?

    static func build(target: AppDelegate) -> NSMenu {
        let main = NSMenu()

        let appItem = NSMenuItem()
        let app = NSMenu()
        app.addItem(withTitle: "About Bananas", action: #selector(NSApplication.orderFrontStandardAboutPanel(_:)), keyEquivalent: "")
        app.addItem(NSMenuItem.separator())
        let signOut = NSMenuItem(title: "Sign Out…", action: #selector(AppDelegate.signOut(_:)), keyEquivalent: "")
        signOut.target = target
        app.addItem(signOut)
        app.addItem(withTitle: "Quit Bananas", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        appItem.submenu = app
        main.addItem(appItem)

        addMenu(to: main, title: "File", items: [
            ("Close Window", #selector(NSWindow.performClose(_:)), "w"),
        ])

        addMenu(to: main, title: "Edit", items: [
            ("Undo", Selector(("undo:")), "z"),
            ("Redo", Selector(("redo:")), "y"),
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
        let offline = NSMenuItem(
            title: "Show Offline Friends",
            action: #selector(AppDelegate.toggleOfflineFriends(_:)),
            keyEquivalent: ""
        )
        offline.target = target
        view.addItem(offline)
        let usernames = NSMenuItem(
            title: "Show Usernames",
            action: #selector(AppDelegate.toggleUsernames(_:)),
            keyEquivalent: ""
        )
        usernames.target = target
        view.addItem(usernames)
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
        offlineItem = offline
        usernamesItem = usernames

        let windowItem = NSMenuItem()
        let window = NSMenu(title: "Window")
        let friends = NSMenuItem(title: "BananaChat", action: #selector(AppDelegate.showBuddyList(_:)), keyEquivalent: "1")
        friends.target = target
        window.addItem(friends)
        let errorLog = NSMenuItem(title: "Error Log", action: #selector(AppDelegate.showErrorLog(_:)), keyEquivalent: "0")
        errorLog.target = target
        window.addItem(errorLog)
        window.addItem(withTitle: "Minimize", action: #selector(NSWindow.performMiniaturize(_:)), keyEquivalent: "m")
        window.addItem(withTitle: "Zoom", action: #selector(NSWindow.performZoom(_:)), keyEquivalent: "")
        let separator = NSMenuItem.separator()
        window.addItem(separator)
        window.addItem(withTitle: "Bring All to Front", action: #selector(NSApplication.arrangeInFront(_:)), keyEquivalent: "")
        windowItem.submenu = window
        main.addItem(windowItem)
        windowMenu = window
        conversationSeparator = separator

        return main
    }

    static func syncAppearance(_ appearance: Appearance) {
        currentItem?.state = appearance == .current ? .on : .off
        classicItem?.state = appearance == .classic ? .on : .off
    }

    static func syncStatusMessages(_ on: Bool) {
        statusItem?.state = on ? .on : .off
    }

    static func syncOfflineFriends(_ on: Bool) {
        offlineItem?.state = on ? .on : .off
    }

    static func syncUsernames(_ on: Bool) {
        usernamesItem?.state = on ? .on : .off
    }

    /// BananaApps → BananaChat submenu: open the chat window, then the Friends actions.
    static func makeBananaChatMenuItem(target: AppDelegate) -> NSMenuItem {
        let chat = NSMenuItem(title: "BananaChat", action: nil, keyEquivalent: "")
        let menu = NSMenu(title: "BananaChat")

        let open = NSMenuItem(
            title: "Show BananaChat",
            action: #selector(AppDelegate.showBuddyList(_:)),
            keyEquivalent: "c"
        )
        open.keyEquivalentModifierMask = [.command, .shift]
        open.target = target
        menu.addItem(open)

        let friends = NSMenuItem(title: "Friends", action: nil, keyEquivalent: "")
        friends.submenu = makeFriendsMenu(target: target)
        menu.addItem(friends)

        chat.submenu = menu
        return chat
    }

    static func makeFriendsMenu(target: AppDelegate) -> NSMenu {
        let menu = NSMenu(title: "Friends")
        let entries: [(String?, Selector?, String?)] = [
            ("Add Friend…", #selector(AppDelegate.addFriend(_:)), "f"),
            ("Get Invite…", #selector(AppDelegate.inviteFriend(_:)), ""),
            ("Remove Friend…", #selector(AppDelegate.removeFriend(_:)), ""),
            ("Block…", #selector(AppDelegate.blockFriend(_:)), ""),
            (nil, nil, nil),
            ("Set My Picture…", #selector(AppDelegate.setMyPicture(_:)), ""),
            ("Set My Status…", #selector(AppDelegate.setMyStatus(_:)), ""),
            ("Set Away Message…", #selector(AppDelegate.setAwayMessage(_:)), ""),
            ("View My Page…", #selector(AppDelegate.viewMyPage(_:)), ""),
            ("View Profile…", #selector(AppDelegate.viewFriendProfile(_:)), ""),
            ("View Conversation History…", #selector(AppDelegate.showHistory(_:)), ""),
        ]
        for entry in entries {
            if entry.0 == nil {
                menu.addItem(NSMenuItem.separator())
            } else {
                let item = NSMenuItem(title: entry.0!, action: entry.1, keyEquivalent: entry.2 ?? "")
                item.target = target
                menu.addItem(item)
            }
        }
        return menu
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

    private static func addMenu(
        to main: NSMenu,
        title: String,
        items: [(String?, Selector?, String?)],
        target: AnyObject? = nil
    ) {
        let item = NSMenuItem()
        let menu = NSMenu(title: title)
        for entry in items {
            if entry.0 == nil {
                menu.addItem(NSMenuItem.separator())
            } else {
                let menuItem = NSMenuItem(title: entry.0!, action: entry.1, keyEquivalent: entry.2 ?? "")
                if entry.1 != nil {
                    menuItem.target = target
                }
                menu.addItem(menuItem)
            }
        }
        item.submenu = menu
        main.addItem(item)
    }
}
