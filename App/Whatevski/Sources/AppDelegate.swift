import AppKit
import ChatCore
import ChatMessaging
import ChatPersistence
import ChatXMPP
import ClassicUI

final class AppDelegate: NSObject, NSApplicationDelegate {
    private var appearance: Appearance = .current
    private let messaging: MessagingClient = MockMessagingClient()
    private let store: MessageStore = EphemeralMessageStore()
    private var buddies: [Buddy] = []
    private var showsStatusMessages = false

    private var buddyListWindow: AppWindowController?
    private var buddyList: BuddyListController?
    private var conversations: [Username: OpenConversation] = [:]

    private struct OpenConversation {
        var window: AppWindowController
        var content: ConversationController
    }

    func applicationWillFinishLaunching(_ notification: Notification) {
        NSApp.mainMenu = MainMenuBuilder.build(target: self)
        MainMenuBuilder.syncAppearance(appearance)
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.regular)
        showBuddyList()
        NSApp.activate(ignoringOtherApps: true)
        Task { [weak self] in
            await self?.consumeEvents()
        }
        Task { [weak self] in
            try? await self?.messaging.connect()
        }
        _ = XMPPMessagingClient.self
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        false
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if !flag {
            showBuddyList()
        }
        return true
    }

    @objc func showBuddyList(_ sender: Any?) {
        showBuddyList()
    }

    @objc func chooseCurrentAppearance(_ sender: Any?) {
        setAppearance(.current)
    }

    @objc func chooseClassicAppearance(_ sender: Any?) {
        setAppearance(.classic)
    }

    @objc func toggleStatusMessages(_ sender: Any?) {
        showsStatusMessages.toggle()
        MainMenuBuilder.syncStatusMessages(showsStatusMessages)
        buddyList?.setShowsStatus(showsStatusMessages)
    }

    @objc func focusConversation(_ sender: NSMenuItem) {
        guard let raw = sender.representedObject as? String, let username = Username(raw) else { return }
        conversations[username]?.window.window?.makeKeyAndOrderFront(nil)
    }

    private func showBuddyList() {
        if let buddyListWindow {
            buddyListWindow.window?.makeKeyAndOrderFront(nil)
            return
        }

        let list = BuddyListController(appearance: appearance)
        list.setBuddies(buddies)
        list.setShowsStatus(showsStatusMessages)
        list.onOpen = { [weak self] buddy in
            self?.openConversation(with: buddy)
        }
        let window = AppWindowController(
            title: "Friends",
            content: list.view,
            appearance: appearance,
            contentSize: NSSize(width: 220, height: 420),
            minSize: NSSize(width: 180, height: 240)
        )
        window.onDidClose = { [weak self] in
            self?.buddyListWindow = nil
            self?.buddyList = nil
        }
        window.window?.setFrameAutosaveName("Friends")
        window.window?.makeKeyAndOrderFront(nil)
        buddyList = list
        buddyListWindow = window
    }

    private func setAppearance(_ appearance: Appearance) {
        self.appearance = appearance
        MainMenuBuilder.syncAppearance(appearance)
        buddyList?.applyAppearance(appearance)
        buddyListWindow?.applyAppearance(appearance)
        for open in conversations.values {
            open.content.applyAppearance(appearance)
            open.window.applyAppearance(appearance)
        }
    }

    private func openConversation(with buddy: Buddy) {
        if let existing = conversations[buddy.username] {
            existing.window.window?.makeKeyAndOrderFront(nil)
            return
        }
        let history = (try? store.recentMessages(with: buddy.username, limit: 200)) ?? []
        let content = ConversationController(buddy: buddy, messages: history, appearance: appearance)
        content.onSend = { [weak self] text in
            self?.send(text, to: buddy)
        }
        let window = AppWindowController(
            title: buddy.displayName.rawValue,
            content: content.view,
            appearance: appearance,
            contentSize: NSSize(width: 380, height: 280),
            minSize: NSSize(width: 260, height: 180)
        )
        window.onDidClose = { [weak self] in
            self?.conversations.removeValue(forKey: buddy.username)
            self?.refreshWindowMenu()
        }
        if let nsWindow = window.window {
            positionConversation(nsWindow)
            nsWindow.makeKeyAndOrderFront(nil)
        }
        conversations[buddy.username] = OpenConversation(window: window, content: content)
        refreshWindowMenu()
    }

    private func positionConversation(_ conversation: NSWindow) {
        let gap: CGFloat = 10
        let stagger = CGFloat(conversations.count) * 24
        var frame = conversation.frame
        guard let friends = buddyListWindow?.window?.frame else {
            conversation.center()
            return
        }
        let screen = buddyListWindow?.window?.screen?.visibleFrame ?? NSScreen.main?.visibleFrame
        let alignedY = friends.maxY - frame.height - stagger
        let rightX = friends.maxX + gap + stagger
        if let screen, rightX + frame.width <= screen.maxX {
            frame.origin = NSPoint(x: rightX, y: alignedY)
        } else {
            frame.origin = NSPoint(x: friends.minX - gap - frame.width - stagger, y: alignedY)
        }
        if let screen {
            frame.origin.x = min(max(frame.origin.x, screen.minX), screen.maxX - frame.width)
            frame.origin.y = min(max(frame.origin.y, screen.minY), screen.maxY - frame.height)
        }
        conversation.setFrame(frame, display: true)
    }

    private func send(_ text: String, to buddy: Buddy) {
        let localID = MessageID()
        let message = Message(
            id: localID,
            counterpart: buddy.username,
            direction: .outgoing,
            body: text,
            state: .sending
        )
        try? store.save(message)
        conversations[buddy.username]?.content.append(message)
        Task {
            try? await messaging.sendMessage(to: buddy.username, text: text, localID: localID)
        }
    }

    private func consumeEvents() async {
        for await event in messaging.events {
            await MainActor.run { [weak self] in
                self?.handle(event)
            }
        }
    }

    private func handle(_ event: MessagingEvent) {
        switch event {
        case .connectionStateChanged:
            break
        case .rosterUpdated(let roster):
            buddies = roster
            buddyList?.setBuddies(roster)
        case .buddyPresenceChanged(let buddy):
            if let index = buddies.firstIndex(where: { $0.username == buddy.username }) {
                buddies[index] = buddy
            }
            buddyList?.setBuddies(buddies)
        case .buddyRequestReceived:
            break
        case .messageReceived(let message):
            try? store.save(message)
            if let open = conversations[message.counterpart] {
                open.content.append(message)
            } else if let buddy = buddies.first(where: { $0.username == message.counterpart }) {
                openConversation(with: buddy)
            }
        case .messageSendStateChanged:
            break
        }
    }

    private func refreshWindowMenu() {
        let items = conversations.values.map {
            (title: $0.content.buddy.displayName.rawValue, username: $0.content.buddy.username.rawValue)
        }
        .sorted { $0.title < $1.title }
        MainMenuBuilder.setConversationItems(items, target: self)
    }
}
