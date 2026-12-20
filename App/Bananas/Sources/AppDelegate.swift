import AppKit
import AppPlugins
import ChatCore
import ChatMessaging
import ChatPersistence
import ChatXMPP
import ClassicUI
import ProfilePages
import Sparkle
import UniformTypeIdentifiers

final class AppDelegate: NSObject, NSApplicationDelegate {
    private let updaterController = SPUStandardUpdaterController(
        startingUpdater: true,
        updaterDelegate: nil,
        userDriverDelegate: nil
    )

    private let appearance: Appearance = .classic
    private var messaging: MessagingClient = XMPPMessagingClient(endpoint: .production)
    private let store: MessageStore = (try? SQLiteMessageStore.applicationDefault()) ?? EphemeralMessageStore()
    private var buddies: [Buddy] = []
    private var showsStatusMessages = AppPreferences.showsStatusMessages
    private var showsOfflineFriends = AppPreferences.showsOfflineFriends
    private var showsUsernames = AppPreferences.showsUsernames
    private var signedIn = false
    private var signedInUsername: Username?
    private var eventsTask: Task<Void, Never>?

    private let pluginRegistry = PluginRegistry()
    private let pluginHost = PluginHostBridge()
    private let pluginMenuDispatcher = PluginMenuDispatcher()

    private var buddyListWindow: AppWindowController?
    private var buddyList: BuddyListController?
    private var accountWindow: AppWindowController?
    private var account: AccountController?
    private var errorLogWindow: AppWindowController?
    private var errorLog: ErrorLogController?
    private var addFriendWindow: AppWindowController?
    private var addFriend: AddFriendController?
    private var statusWindow: AppWindowController?
    private var status: StatusController?
    private var awayWindow: AppWindowController?
    private var away: AwayMessageController?
    private var inviteWindow: AppWindowController?
    private var invite: InviteController?
    private var profileWindows: [Username: AppWindowController] = [:]
    private var profileContents: [Username: ProfileViewController] = [:]
    private var conversations: [Username: OpenConversation] = [:]
    private var isBringingChatsForward = false
    private var lastMessageAt: Date?
    private var autoIdleActive = false
    private var messageIdleTimer: Timer?

    private static let messageIdleInterval: TimeInterval = 30 * 60

    private struct OpenConversation {
        var window: AppWindowController
        var content: ConversationController
    }

    func applicationWillFinishLaunching(_ notification: Notification) {
        // Separate windows by default. Current can still Show Tab Bar; Classic cannot.
        NSWindow.allowsAutomaticWindowTabbing = false
        AppPreferences.appearance = .classic
        NSApp.mainMenu = MainMenuBuilder.build(target: self, updaterController: updaterController)
        startPlugins()
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)
        startEventLoop()
        if let credentials = AccountKeychain.load() {
            Task { [weak self] in
                await self?.signIn(
                    username: credentials.username,
                    password: credentials.password,
                    persistCredentials: false
                )
            }
        } else {
            showAccount()
        }
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        false
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if !flag {
            if signedIn {
                showBuddyList()
            } else {
                showAccount()
            }
        }
        return true
    }

    @objc func signOut(_ sender: Any?) {
        Task { [weak self] in
            await self?.performSignOut()
        }
    }

    @objc func setMyPicture(_ sender: Any?) {
        guard let username = signedInUsername else { return }
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.jpeg, .png, .webP]
        panel.canChooseFiles = true
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        guard panel.runModal() == .OK, let url = panel.url, let image = NSImage(contentsOf: url),
              let jpeg = AvatarStore.jpeg(from: image) else {
            return
        }
        AvatarStore.save(jpeg, for: username)
        buddyList?.reloadAvatars()
        Task {
            try? await messaging.publishAvatar(jpeg)
        }
    }

    @objc func showBuddyList(_ sender: Any?) {
        if signedIn {
            showBuddyList()
        } else {
            showAccount()
        }
    }

    @objc func showErrorLog(_ sender: Any?) {
        presentErrorLog()
    }

    @objc func addFriend(_ sender: Any?) {
        showAddFriend()
    }

    @objc func inviteFriend(_ sender: Any?) {
        showInvite()
    }

    @objc func removeFriend(_ sender: Any?) {
        if let buddy = buddyList?.selectedBuddy() {
            confirmRemove(buddy)
        } else {
            showUsernamePrompt(
                title: "Remove Friend",
                prompt: "Enter the username to remove.",
                actionTitle: "Remove",
                busyText: "Removing…"
            ) { [weak self] username in
                Task { await self?.removeFriend(username: username) }
            }
        }
    }

    @objc func blockFriend(_ sender: Any?) {
        if let buddy = buddyList?.selectedBuddy() {
            confirmBlock(buddy)
        } else {
            showUsernamePrompt(
                title: "Block",
                prompt: "Enter the username to block.",
                actionTitle: "Block",
                busyText: "Blocking…"
            ) { [weak self] username in
                Task { await self?.blockFriend(username: username) }
            }
        }
    }

    @objc func setMyStatus(_ sender: Any?) {
        showStatus()
    }

    @objc func setAwayMessage(_ sender: Any?) {
        showAwayMessage()
    }

    @objc func viewMyPage(_ sender: Any?) {
        guard let username = signedInUsername else { return }
        showProfile(for: username)
    }

    @objc func viewFriendProfile(_ sender: Any?) {
        if let buddy = buddyList?.selectedBuddy() {
            showProfile(for: buddy.username)
        }
    }

    @objc func showHistory(_ sender: Any?) {
        if let buddy = buddyList?.selectedBuddy() {
            openConversation(with: buddy)
            return
        }
        showUsernamePrompt(
            title: "Conversation History",
            prompt: "Enter a username to open the conversation.",
            actionTitle: "Open",
            busyText: "Opening…"
        ) { [weak self] username in
            self?.openConversation(for: username)
        }
    }

    @objc func toggleStatusMessages(_ sender: Any?) {
        showsStatusMessages.toggle()
        AppPreferences.showsStatusMessages = showsStatusMessages
        MainMenuBuilder.syncStatusMessages(showsStatusMessages)
        buddyList?.setShowsStatus(showsStatusMessages)
    }

    @objc func toggleOfflineFriends(_ sender: Any?) {
        showsOfflineFriends.toggle()
        AppPreferences.showsOfflineFriends = showsOfflineFriends
        MainMenuBuilder.syncOfflineFriends(showsOfflineFriends)
        buddyList?.setShowsOffline(showsOfflineFriends)
    }

    @objc func toggleUsernames(_ sender: Any?) {
        showsUsernames.toggle()
        AppPreferences.showsUsernames = showsUsernames
        MainMenuBuilder.syncUsernames(showsUsernames)
        buddyList?.setShowsUsernames(showsUsernames)
    }

    @objc func focusConversation(_ sender: NSMenuItem) {
        guard let raw = sender.representedObject as? String, let username = Username(raw) else { return }
        conversations[username]?.window.window?.makeKeyAndOrderFront(nil)
    }

    private func showBuddyList() {
        guard signedIn else {
            showAccount()
            return
        }
        if buddyListWindow != nil {
            bringOpenChatsToFront()
            refreshSelfBar()
            return
        }

        let list = BuddyListController(appearance: appearance)
        list.setBuddies(buddies)
        list.setShowsStatus(showsStatusMessages)
        list.setShowsOffline(showsOfflineFriends)
        list.setShowsUsernames(showsUsernames)
        list.setAvatarProvider { AvatarStore.image(for: $0) }
        list.onOpen = { [weak self] buddy in
            self?.openConversation(with: buddy)
        }
        list.onRemove = { [weak self] buddy in
            self?.confirmRemove(buddy)
        }
        list.onBlock = { [weak self] buddy in
            self?.confirmBlock(buddy)
        }
        list.onSetPicture = { [weak self] in
            self?.setMyPicture(nil)
        }
        list.onSetStatus = { [weak self] in
            self?.showStatus()
        }
        list.onSetAwayMessage = { [weak self] in
            self?.showAwayMessage()
        }
        list.onViewProfile = { [weak self] buddy in
            self?.showProfile(for: buddy.username)
        }
        list.onViewMyPage = { [weak self] in
            guard let username = self?.signedInUsername else { return }
            self?.showProfile(for: username)
        }
        // Min height covers 5 list rows + self bar + padding (plugins grow via fitWindow).
        let minListRows: CGFloat = 5
        let rowHeight: CGFloat = showsStatusMessages
            ? (appearance == .classic ? ClassicMetrics.standard.listRowHeightWithStatus : 40)
            : (appearance == .classic ? ClassicMetrics.standard.listRowHeight : 28)
        let listInset: CGFloat = appearance == .classic ? 2 : 0
        let listPadTop: CGFloat = 3
        let pad: CGFloat = appearance == .classic ? ClassicMetrics.standard.contentInset : 12
        let minContentHeight = listPadTop
            + minListRows * rowHeight + listInset
            + ClassicMetrics.standard.spacingSmall
            + ClassicMetrics.standard.separatorThickness
            + ClassicMetrics.standard.spacingSmall
            + 44
            + pad
        let friendsWidth = AppPreferences.friendsContentWidth
        let window = AppWindowController(
            title: "BananaChat",
            content: list.view,
            appearance: appearance,
            contentSize: NSSize(width: friendsWidth, height: max(minContentHeight, 280)),
            minSize: NSSize(width: 180, height: minContentHeight)
        )
        let persistFriendsWidth = { [weak window] in
            guard let window, !window.suppressFrameCallbacks, let body = window.bodySize() else { return }
            AppPreferences.friendsContentWidth = body.width
        }
        window.onDidClose = { [weak self] in
            persistFriendsWidth()
            self?.buddyListWindow = nil
            self?.buddyList = nil
        }
        window.onDidBecomeKey = { [weak self] in
            self?.bringOpenChatsToFront()
        }
        window.suppressFrameCallbacks = true
        if let nsWindow = window.window {
            var topLeft: NSPoint?
            if nsWindow.setFrameUsingName("Friends") {
                topLeft = NSPoint(x: nsWindow.frame.minX, y: nsWindow.frame.maxY)
            }
            window.setFrameAutosaveName("Friends")
            buddyList = list
            buddyListWindow = window
            syncPluginPanels()
            refreshSelfBar()
            var body = list.preferredContentSize()
            body.width = friendsWidth
            window.setBodySize(body)
            if let topLeft {
                var frame = nsWindow.frame
                frame.origin = NSPoint(x: topLeft.x, y: topLeft.y - frame.height)
                nsWindow.setFrame(frame, display: true)
            }
            // Autosave can re-apply an old width — force remembered width last.
            window.setBodySize(body)
            nsWindow.makeKeyAndOrderFront(nil)
        } else {
            buddyList = list
            buddyListWindow = window
            syncPluginPanels()
            refreshSelfBar()
        }
        window.suppressFrameCallbacks = false
        window.onFrameChanged = persistFriendsWidth
    }

    /// Raises every visible conversation, then keeps the friends window key and frontmost.
    /// Used when BananaChat is focused or shown with its shortcut.
    private func bringOpenChatsToFront() {
        guard !isBringingChatsForward else { return }
        isBringingChatsForward = true
        defer { isBringingChatsForward = false }

        NSApp.activate(ignoringOtherApps: true)
        let chats = conversations.values
            .compactMap(\.window.window)
            .filter(\.isVisible)
            .sorted { $0.orderedIndex > $1.orderedIndex }
        for chat in chats {
            chat.orderFront(nil)
        }
        buddyListWindow?.window?.makeKeyAndOrderFront(nil)
    }

    private func syncPluginPanels() {
        guard let buddyList else { return }
        let panels = pluginHost.panels.map { ($0.pluginID, $0.title, $0.content) }
        buddyList.setPluginPanels(panels)
    }

    private func refreshSelfBar() {
        guard let username = signedInUsername else { return }
        let display = DisplayName.visibleName(
            nickname: AppPreferences.displayName(for: username),
            username: username
        )
        var presence = AppPreferences.lastPresence
        if presence == .offline {
            presence = .online
        }
        if autoIdleActive {
            presence = .idle
        }
        buddyList?.setSelf(
            username: username,
            displayName: display,
            presence: presence,
            statusText: AppPreferences.awayMessage
        )
    }

    private func startPlugins() {
        pluginHost.appearanceProvider = { [weak self] in
            self?.appearance ?? .classic
        }
        pluginHost.onRequestShowMainWindow = { [weak self] in
            self?.showBuddyList()
        }
        pluginHost.onPanelsChanged = { [weak self] in
            self?.syncPluginPanels()
        }
        pluginHost.onMainPanelLayoutInvalidated = { [weak self] in
            self?.buddyList?.fitContent()
        }
        pluginHost.signedInUsernameProvider = { [weak self] in
            self?.signedInUsername
        }
        pluginHost.rosterProvider = { [weak self] in
            self?.buddies ?? []
        }
        pluginHost.avatarProvider = { username in
            AvatarStore.load(for: username)
        }
        pluginHost.displayNameProvider = { [weak self] username in
            guard let self else { return nil }
            if username == self.signedInUsername {
                return DisplayName.visibleName(
                    nickname: AppPreferences.displayName(for: username),
                    username: username
                )
            }
            return self.buddies.first(where: { $0.username == username })?.displayName
                ?? DisplayName.visibleName(nickname: nil, username: username)
        }
        pluginHost.onSetAvatar = { [weak self] jpeg in
            guard let self, let username = self.signedInUsername else { return }
            AvatarStore.save(jpeg, for: username)
            await MainActor.run {
                self.buddyList?.reloadAvatars()
                self.refreshSelfBar()
            }
            try await self.messaging.publishAvatar(jpeg)
        }
        pluginHost.onChooseAvatar = { [weak self] in
            guard let self else { return nil }
            return await MainActor.run { () -> Data? in
                guard let username = self.signedInUsername else { return nil }
                let panel = NSOpenPanel()
                panel.allowedContentTypes = [.jpeg, .png, .webP]
                panel.canChooseFiles = true
                panel.allowsMultipleSelection = false
                panel.canChooseDirectories = false
                guard panel.runModal() == .OK, let url = panel.url,
                      let image = NSImage(contentsOf: url),
                      let jpeg = AvatarStore.jpeg(from: image) else {
                    return nil
                }
                AvatarStore.save(jpeg, for: username)
                self.buddyList?.reloadAvatars()
                self.refreshSelfBar()
                Task {
                    try? await self.messaging.publishAvatar(jpeg)
                }
                return jpeg
            }
        }
        pluginHost.onSetDisplayName = { [weak self] name in
            guard let self, let username = self.signedInUsername else { return }
            AppPreferences.setDisplayName(name.rawValue, for: username)
            if let jpeg = AvatarStore.load(for: username) {
                try await self.messaging.publishAvatar(jpeg)
            }
            try await self.messaging.publishDisplayName(name)
            await MainActor.run {
                self.refreshSelfBar()
            }
        }
        pluginHost.onFetchProfile = { [weak self] username in
            guard let self else { return UserProfile() }
            return try await self.messaging.fetchProfile(for: username)
        }
        pluginHost.onPublishProfile = { [weak self] profile in
            guard let self else { return }
            try await self.messaging.publishProfile(profile)
        }
        pluginHost.otherPluginLaunchesProvider = { [weak self] excluding in
            guard let self else { return [] }
            return self.pluginRegistry.menuSections().compactMap { section in
                guard section.metadata.id != excluding,
                      let item = section.items.first
                else { return nil }
                return PluginLaunch(
                    id: section.metadata.id,
                    title: item.title,
                    summary: section.metadata.summary,
                    action: item.action
                )
            }
        }
        for plugin in BuiltInPlugins.make() {
            pluginRegistry.register(plugin)
        }
        pluginRegistry.activateAll(host: pluginHost)
        refreshPluginMenu()
    }

    private func refreshPluginMenu() {
        guard let mainMenu = NSApp.mainMenu else { return }
        pluginMenuDispatcher.install(
            leadingItems: [MainMenuBuilder.makeBananaChatMenuItem(target: self)],
            sections: pluginRegistry.menuSections(),
            into: mainMenu
        )
        MainMenuBuilder.syncListOptions(
            offline: showsOfflineFriends,
            usernames: showsUsernames,
            status: showsStatusMessages
        )
    }

    private func showProfile(for username: Username) {
        guard signedIn else { return }
        if let existing = profileWindows[username] {
            existing.window?.makeKeyAndOrderFront(nil)
            return
        }
        let content = ProfileViewController()
        content.showLoading()
        let title: String
        if username == signedInUsername {
            title = "My Page"
        } else if let buddy = buddies.first(where: { $0.username == username }) {
            title = buddy.displayName.rawValue
        } else {
            title = username.rawValue
        }
        let window = AppWindowController(
            title: title,
            content: content.view,
            appearance: appearance,
            contentSize: NSSize(width: 400, height: 320),
            minSize: NSSize(width: 240, height: 160)
        )
        var didPlace = false
        content.onDocumentSize = { [weak window] size in
            guard let window else { return }
            window.fitBody(to: size)
            if !didPlace {
                didPlace = true
                window.window?.center()
            }
        }
        window.onDidClose = { [weak self] in
            self?.profileWindows.removeValue(forKey: username)
            self?.profileContents.removeValue(forKey: username)
        }
        window.window?.center()
        window.window?.makeKeyAndOrderFront(nil)
        profileWindows[username] = window
        profileContents[username] = content
        window.setTitleAvatar(
            image: AvatarStore.image(for: username),
            initials: title
        )
        Task {
            await self.loadProfilePage(username: username, into: content, window: window)
        }
    }

    private func loadProfilePage(
        username: Username,
        into content: ProfileViewController,
        window: AppWindowController
    ) async {
        do {
            let profile = try await messaging.fetchProfile(for: username)
            let display: DisplayName
            if username == signedInUsername {
                display = DisplayName.visibleName(
                    nickname: AppPreferences.displayName(for: username),
                    username: username
                )
            } else if let buddy = buddies.first(where: { $0.username == username }) {
                display = buddy.displayName
            } else {
                display = DisplayName(username.rawValue) ?? .fallback
            }
            let friendUsers = profile.topFriends
            let friends: [ProfileFriendDisplay] = friendUsers.map { user in
                let jpeg = AvatarStore.load(for: user)
                if let buddy = buddies.first(where: { $0.username == user }) {
                    return ProfileFriendDisplay(
                        username: user,
                        displayName: buddy.displayName,
                        avatarJPEG: jpeg
                    )
                }
                return ProfileFriendDisplay(
                    username: user,
                    displayName: DisplayName(user.rawValue) ?? .fallback,
                    avatarJPEG: jpeg
                )
            }
            let isSelf = username == signedInUsername
            let isBuddy = buddies.contains(where: { $0.username == username })
            let html = ProfilePageHTML.render(
                .init(
                    username: username,
                    displayName: display,
                    profile: profile,
                    friends: friends,
                    avatarJPEG: AvatarStore.load(for: username),
                    canAdd: !isSelf && !isBuddy,
                    canChat: !isSelf
                )
            )
            await MainActor.run {
                content.onAction = { [weak self] action in
                    guard let self else { return }
                    switch action {
                    case .add:
                        Task { await self.addFriend(username: username) }
                    case .chat:
                        self.openConversation(for: username)
                    case .chatWithFriend(let friend):
                        self.openConversation(for: friend)
                    }
                }
                content.show(html: html)
                window.window?.title = display.rawValue
                window.setTitleAvatar(
                    image: AvatarStore.image(for: username),
                    initials: display.rawValue
                )
            }
        } catch {
            await MainActor.run {
                content.showError("Could not load this page.")
            }
        }
    }

    private func openConversation(with buddy: Buddy) {
        if let existing = conversations[buddy.username] {
            existing.window.window?.makeKeyAndOrderFront(nil)
            return
        }
        let history = signedInUsername.flatMap {
            try? store.recentMessages(account: $0, with: buddy.username, limit: 200)
        } ?? []
        let content = ConversationController(buddy: buddy, messages: history, appearance: appearance)
        content.onSend = { [weak self] text in
            self?.send(text, to: buddy)
        }
        content.onViewProfile = { [weak self] in
            self?.showProfile(for: buddy.username)
        }
        let contentSize = AppPreferences.conversationContentSize
        let window = AppWindowController(
            title: buddy.displayName.rawValue,
            content: content.view,
            appearance: appearance,
            contentSize: contentSize,
            minSize: NSSize(width: 260, height: 180)
        )
        let persistConversationSize = { [weak window] in
            guard let window, !window.suppressFrameCallbacks, let body = window.bodySize() else { return }
            AppPreferences.conversationContentSize = body
        }
        window.onDidClose = { [weak self] in
            persistConversationSize()
            self?.conversations.removeValue(forKey: buddy.username)
            self?.refreshWindowMenu()
        }
        let autosaveName = "Conversation.\(buddy.username.rawValue)"
        window.suppressFrameCallbacks = true
        if let nsWindow = window.window {
            // Autosave restores the full frame (including stale 380 widths).
            // Keep only the origin; force remembered size last so width sticks.
            var topLeft: NSPoint?
            if nsWindow.setFrameUsingName(autosaveName) {
                topLeft = NSPoint(x: nsWindow.frame.minX, y: nsWindow.frame.maxY)
            }
            window.setFrameAutosaveName(autosaveName)
            window.setBodySize(contentSize)
            if let topLeft {
                var frame = nsWindow.frame
                frame.origin = NSPoint(x: topLeft.x, y: topLeft.y - frame.height)
                nsWindow.setFrame(frame, display: true)
            } else {
                positionConversation(nsWindow)
            }
            // setFrameAutosaveName can re-apply the old size — force once more.
            window.setBodySize(contentSize)
            nsWindow.makeKeyAndOrderFront(nil)
        }
        window.suppressFrameCallbacks = false
        window.onFrameChanged = persistConversationSize
        window.setTitleAvatar(
            image: AvatarStore.image(for: buddy.username),
            initials: buddy.displayName.rawValue
        )
        conversations[buddy.username] = OpenConversation(window: window, content: content)
        content.focusComposeField()
        content.scrollTranscriptToEnd()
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
        guard let account = signedInUsername else { return }
        let localID = MessageID()
        let message = Message(
            id: localID,
            counterpart: buddy.username,
            direction: .outgoing,
            body: text,
            state: .sending
        )
        _ = try? store.save(message, account: account)
        conversations[buddy.username]?.content.append(message)
        noteMessageActivity()
        Task {
            try? await messaging.sendMessage(to: buddy.username, text: text, localID: localID)
        }
    }

    private func handle(_ event: MessagingEvent) {
        switch event {
        case .connectionStateChanged:
            break
        case .rosterUpdated(let roster):
            buddies = roster
            buddyList?.setBuddies(roster)
            for buddy in roster {
                conversations[buddy.username]?.window.window?.title = buddy.displayName.rawValue
                conversations[buddy.username]?.window.setTitleAvatar(
                    image: AvatarStore.image(for: buddy.username),
                    initials: buddy.displayName.rawValue
                )
            }
        case .buddyPresenceChanged(let buddy):
            if let index = buddies.firstIndex(where: { $0.username == buddy.username }) {
                buddies[index] = buddy
            }
            buddyList?.setBuddies(buddies)
        case .buddyRequestReceived(let username, let displayName):
            presentBuddyRequest(username: username, displayName: displayName)
        case .messageReceived(let message):
            let inserted = signedInUsername.flatMap {
                try? store.save(message, account: $0)
            } ?? true
            if inserted {
                noteMessageActivity()
                let existing = conversations[message.counterpart]
                let alreadyLooking = existing?.window.window?.isKeyWindow == true
                if !alreadyLooking {
                    IncomingSound.play()
                    NSApp.requestUserAttention(.informationalRequest)
                }
                if let open = existing {
                    open.content.append(message)
                } else {
                    let buddy = buddies.first(where: { $0.username == message.counterpart })
                        ?? Buddy(
                            username: message.counterpart,
                            displayName: DisplayName(message.counterpart.rawValue)
                                ?? DisplayName("Friend")!
                        )
                    openConversation(with: buddy)
                }
            }
        case .messageSendStateChanged(let id, let state):
            for open in conversations.values {
                open.content.updateSendState(id, state)
            }
        case .avatarReceived(let username, let jpeg):
            AvatarStore.save(jpeg, for: username)
            buddyList?.reloadAvatars()
            if username == signedInUsername {
                refreshSelfBar()
            }
            if let open = conversations[username] {
                let initials = open.content.buddy.displayName.rawValue
                open.window.setTitleAvatar(image: AvatarStore.image(for: username), initials: initials)
            }
        }
    }

    private func showAccount() {
        if let accountWindow {
            accountWindow.window?.makeKeyAndOrderFront(nil)
            return
        }
        let content = AccountController(appearance: appearance)
        content.onSignIn = { [weak self] username, password in
            Task { await self?.signIn(username: username, password: password) }
        }
        content.onCreateAccount = { [weak self] invite, username, name, password in
            Task { await self?.createAccount(invite: invite, username: username, displayName: name, password: password) }
        }
        content.loadViewIfNeeded()
        let size = content.preferredContentSize()
        let window = AppWindowController(
            title: "Sign In",
            content: content.view,
            appearance: appearance,
            contentSize: size,
            minSize: NSSize(width: 280, height: 260)
        )
        window.onDidClose = { [weak self] in
            self?.accountWindow = nil
            self?.account = nil
        }
        window.window?.center()
        window.window?.makeKeyAndOrderFront(nil)
        account = content
        accountWindow = window
    }

    private func showAddFriend() {
        showUsernamePrompt(
            title: "Add Friend",
            prompt: "Enter a username.",
            actionTitle: "Add",
            busyText: "Adding friend…"
        ) { [weak self] username in
            Task { await self?.addFriend(username: username) }
        }
    }

    private func showUsernamePrompt(
        title: String,
        prompt: String,
        actionTitle: String,
        busyText: String,
        handler: @escaping (Username) -> Void
    ) {
        guard signedIn else { return }
        addFriendWindow?.window?.close()
        let content = AddFriendController(
            appearance: appearance,
            prompt: prompt,
            actionTitle: actionTitle,
            busyText: busyText
        )
        content.onAdd = handler
        let window = AppWindowController(
            title: title,
            content: content.view,
            appearance: appearance,
            contentSize: NSSize(width: 280, height: 180),
            minSize: NSSize(width: 240, height: 160)
        )
        window.onDidClose = { [weak self] in
            self?.addFriendWindow = nil
            self?.addFriend = nil
        }
        window.window?.center()
        window.window?.makeKeyAndOrderFront(nil)
        addFriend = content
        addFriendWindow = window
    }

    private func showStatus() {
        guard signedIn else { return }
        if let statusWindow {
            statusWindow.window?.makeKeyAndOrderFront(nil)
            return
        }
        let content = StatusController(appearance: appearance, message: AppPreferences.awayMessage)
        content.onChoose = { [weak self] presence, message in
            Task { await self?.setPresence(presence, statusText: message) }
        }
        content.onSaveMessage = { [weak self] text in
            Task { await self?.saveAwayMessage(text) }
        }
        let window = AppWindowController(
            title: "My Status",
            content: content.view,
            appearance: appearance,
            contentSize: NSSize(width: 300, height: 280),
            minSize: NSSize(width: 260, height: 240)
        )
        window.onDidClose = { [weak self] in
            self?.statusWindow = nil
            self?.status = nil
        }
        window.window?.center()
        window.window?.makeKeyAndOrderFront(nil)
        status = content
        statusWindow = window
    }

    private func showAwayMessage() {
        guard signedIn else { return }
        if let awayWindow {
            awayWindow.window?.makeKeyAndOrderFront(nil)
            return
        }
        let content = AwayMessageController(appearance: appearance, message: AppPreferences.awayMessage)
        content.onSave = { [weak self] text in
            Task { await self?.saveAwayMessage(text) }
        }
        let window = AppWindowController(
            title: "Away Message",
            content: content.view,
            appearance: appearance,
            contentSize: NSSize(width: 320, height: 160),
            minSize: NSSize(width: 260, height: 140)
        )
        window.onDidClose = { [weak self] in
            self?.awayWindow = nil
            self?.away = nil
        }
        window.window?.center()
        window.window?.makeKeyAndOrderFront(nil)
        away = content
        awayWindow = window
    }

    private func showInvite() {
        guard signedIn else { return }
        if let inviteWindow {
            inviteWindow.window?.makeKeyAndOrderFront(nil)
            return
        }
        let content = InviteController(appearance: appearance)
        content.onCreate = { [weak self] in
            Task { await self?.createInvite() }
        }
        let window = AppWindowController(
            title: "Invite",
            content: content.view,
            appearance: appearance,
            contentSize: NSSize(width: 360, height: 200),
            minSize: NSSize(width: 300, height: 180)
        )
        window.onDidClose = { [weak self] in
            self?.inviteWindow = nil
            self?.invite = nil
        }
        window.window?.center()
        window.window?.makeKeyAndOrderFront(nil)
        invite = content
        inviteWindow = window
        Task { await createInvite() }
    }

    private func createInvite() async {
        await MainActor.run {
            invite?.setBusy(true)
        }
        do {
            let created = try await messaging.createInvite()
            await MainActor.run {
                invite?.setInvite(created)
            }
        } catch {
            await MainActor.run {
                let clientError = error as? MessagingClientError
                let short = clientError?.message ?? error.localizedDescription
                if let clientError, clientError.detail.isEmpty {
                    invite?.setError(short)
                    return
                }
                invite?.setError("\(short) See Error Log.")
                if errorLog == nil {
                    errorLog = ErrorLogController(appearance: appearance)
                }
                errorLog?.append(title: "Could not create invite", body: verboseErrorText(error))
                presentErrorLog()
            }
        }
    }

    private func addFriend(username: Username) async {
        if username == signedInUsername {
            await MainActor.run {
                addFriend?.setError("That's you.")
            }
            return
        }
        if buddies.contains(where: { $0.username == username }) {
            await MainActor.run {
                addFriend?.setError("They're already on your list.")
            }
            return
        }
        do {
            try await messaging.addBuddy(username: username)
            await MainActor.run {
                addFriendWindow?.window?.close()
                if let window = profileWindows[username],
                   let content = profileContents[username] {
                    Task { await self.loadProfilePage(username: username, into: content, window: window) }
                }
            }
        } catch {
            await MainActor.run {
                let clientError = error as? MessagingClientError
                let short = clientError?.message ?? error.localizedDescription
                if let clientError, clientError.detail.isEmpty {
                    addFriend?.setError(short)
                    return
                }
                addFriend?.setError("\(short) See Error Log.")
                if errorLog == nil {
                    errorLog = ErrorLogController(appearance: appearance)
                }
                errorLog?.append(title: "Could not add friend", body: verboseErrorText(error))
                presentErrorLog()
            }
        }
    }

    private func confirmRemove(_ buddy: Buddy) {
        guard confirm(
            "Remove \(buddy.displayName.rawValue)?",
            info: "They will be taken off your friend list.",
            button: "Remove"
        ) else { return }
        Task { await removeFriend(username: buddy.username) }
    }

    private func confirmBlock(_ buddy: Buddy) {
        guard confirm(
            "Block \(buddy.displayName.rawValue)?",
            info: "They will be blocked and removed from your friend list.",
            button: "Block"
        ) else { return }
        Task { await blockFriend(username: buddy.username) }
    }

    private func confirm(_ title: String, info: String, button: String) -> Bool {
        let alert = NSAlert()
        alert.messageText = title
        alert.informativeText = info
        alert.addButton(withTitle: button)
        alert.addButton(withTitle: "Cancel")
        return alert.runModal() == .alertFirstButtonReturn
    }

    private func presentBuddyRequest(username: Username, displayName: DisplayName?) {
        let name = displayName?.rawValue ?? username.rawValue
        let alert = NSAlert()
        alert.messageText = "\(name) wants to be your friend"
        if displayName != nil, displayName?.rawValue != username.rawValue {
            alert.informativeText = "Username: \(username.rawValue)"
        } else {
            alert.informativeText = "Accept to add them to your friend list."
        }
        alert.addButton(withTitle: "Accept")
        alert.addButton(withTitle: "Decline")
        let accepted = alert.runModal() == .alertFirstButtonReturn
        Task {
            do {
                if accepted {
                    try await messaging.acceptRequest(username)
                } else {
                    try await messaging.declineRequest(username)
                }
            } catch {
                await MainActor.run {
                    presentActionError(
                        error,
                        title: accepted ? "Could not accept friend" : "Could not decline friend"
                    )
                }
            }
        }
    }

    private func removeFriend(username: Username) async {
        do {
            try await messaging.removeBuddy(username)
            await MainActor.run {
                addFriendWindow?.window?.close()
            }
        } catch {
            await MainActor.run {
                presentActionError(error, title: "Could not remove friend")
            }
        }
    }

    private func blockFriend(username: Username) async {
        do {
            try await messaging.block(username)
            try? await messaging.removeBuddy(username)
            await MainActor.run {
                addFriendWindow?.window?.close()
            }
        } catch {
            await MainActor.run {
                presentActionError(error, title: "Could not block")
            }
        }
    }

    private func setPresence(_ presence: Presence, statusText: String? = nil) async {
        autoIdleActive = false
        messageIdleTimer?.invalidate()
        if let statusText {
            AppPreferences.awayMessage = statusText
        }
        let status = statusText ?? AppPreferences.awayMessage
        do {
            try await messaging.setPresence(presence, statusText: status)
            AppPreferences.lastPresence = presence
            await MainActor.run {
                statusWindow?.window?.close()
                refreshSelfBar()
                if presence == .online {
                    scheduleMessageIdleCheck()
                }
            }
        } catch {
            await MainActor.run {
                presentActionError(error, title: "Could not set status")
            }
        }
    }

    private func saveAwayMessage(_ text: String) async {
        AppPreferences.awayMessage = text
        let presence = AppPreferences.lastPresence == .offline ? .away : AppPreferences.lastPresence
        do {
            try await messaging.setPresence(presence, statusText: text)
            AppPreferences.lastPresence = presence
            await MainActor.run {
                awayWindow?.window?.close()
                statusWindow?.window?.close()
                refreshSelfBar()
            }
        } catch {
            await MainActor.run {
                presentActionError(error, title: "Could not set away message")
            }
        }
    }

    private func openConversation(for username: Username) {
        addFriendWindow?.window?.close()
        let buddy = buddies.first(where: { $0.username == username })
            ?? Buddy(
                username: username,
                displayName: DisplayName(username.rawValue) ?? DisplayName("Friend")!
            )
        openConversation(with: buddy)
    }

    private func presentActionError(_ error: Error, title: String) {
        let short = (error as? MessagingClientError)?.message ?? error.localizedDescription
        addFriend?.setError("\(short) See Error Log.")
        if errorLog == nil {
            errorLog = ErrorLogController(appearance: appearance)
        }
        errorLog?.append(title: title, body: verboseErrorText(error))
        presentErrorLog()
    }

    func validateMenuItem(_ menuItem: NSMenuItem) -> Bool {
        switch menuItem.action {
        case #selector(addFriend(_:)),
             #selector(inviteFriend(_:)),
             #selector(removeFriend(_:)),
             #selector(blockFriend(_:)),
             #selector(setMyPicture(_:)),
             #selector(setMyStatus(_:)),
             #selector(setAwayMessage(_:)),
             #selector(viewMyPage(_:)),
             #selector(viewFriendProfile(_:)),
             #selector(showHistory(_:)),
             #selector(signOut(_:)),
             #selector(toggleOfflineFriends(_:)),
             #selector(toggleUsernames(_:)),
             #selector(toggleStatusMessages(_:)):
            return signedIn
        default:
            return true
        }
    }

    private func applyStoredPresence() async throws {
        let presence = AppPreferences.lastPresence == .offline ? .online : AppPreferences.lastPresence
        try await messaging.setPresence(presence, statusText: AppPreferences.awayMessage)
    }

    private func startEventLoop() {
        eventsTask?.cancel()
        let client = messaging
        eventsTask = Task { [weak self] in
            for await event in client.events {
                await MainActor.run {
                    self?.handle(event)
                }
            }
        }
    }

    private func replaceMessaging() {
        eventsTask?.cancel()
        let previous = messaging
        messaging = XMPPMessagingClient(endpoint: .production)
        startEventLoop()
        Task {
            await previous.disconnect()
        }
    }

    private func signIn(username: Username, password: String, persistCredentials: Bool = true) async {
        AppPreferences.lastUsername = username.rawValue
        // Clear polluted legacy shared display name from other accounts on this Mac.
        UserDefaults.standard.removeObject(forKey: "displayName")
        replaceMessaging()
        do {
            try await messaging.authenticate(username: username, password: password)
            if persistCredentials {
                AccountKeychain.save(.init(username: username, password: password))
            }
            signedInUsername = username
            signedIn = true
            try? await applyStoredPresence()
            beginMessageIdleMonitoring()
            await MainActor.run {
                accountWindow?.window?.close()
                showBuddyList()
                pluginRegistry.sessionDidChange(signedIn: true)
                refreshPluginMenu()
            }
            await ensureWelcomeBuddy(for: username)
            await ensureDefaultAvatar(for: username)
        } catch {
            await MainActor.run {
                presentAccountError(error, title: "Could not sign in")
            }
        }
    }

    private func createAccount(
        invite: String,
        username: Username,
        displayName: DisplayName,
        password: String
    ) async {
        AppPreferences.lastUsername = username.rawValue
        AppPreferences.setDisplayName(displayName.rawValue, for: username)
        replaceMessaging()
        do {
            try await messaging.register(
                username: username,
                password: password,
                displayName: displayName,
                inviteToken: invite
            )
            AccountKeychain.save(.init(username: username, password: password))
            signedInUsername = username
            signedIn = true
            try? await applyStoredPresence()
            beginMessageIdleMonitoring()
            await MainActor.run {
                accountWindow?.window?.close()
                showBuddyList()
                pluginRegistry.sessionDidChange(signedIn: true)
                refreshPluginMenu()
            }
            await ensureWelcomeBuddy(for: username)
            await ensureDefaultAvatar(for: username)
        } catch {
            await MainActor.run {
                presentAccountError(error, title: "Could not create the account")
            }
        }
    }

    /// Prosody `mod_welcome_buddy` seeds Tom on register; this covers older
    /// accounts and admin account-only invites that never got a roster contact.
    private func ensureWelcomeBuddy(for username: Username) async {
        guard username.rawValue != "tom", let tom = Username("tom") else { return }
        for _ in 0..<20 {
            if buddies.contains(where: { $0.username == tom }) { return }
            try? await Task.sleep(nanoseconds: 100_000_000)
            guard signedIn, signedInUsername == username else { return }
        }
        guard signedIn, signedInUsername == username else { return }
        if buddies.contains(where: { $0.username == tom }) { return }
        try? await messaging.addBuddy(username: tom)
    }

    /// If local + server vCard have no photo, fetch DiceBear glass and publish it.
    private func ensureDefaultAvatar(for username: Username) async {
        if AvatarStore.load(for: username) != nil { return }
        // Own vCard is requested on authenticate; wait briefly before assigning a default.
        for _ in 0..<20 {
            try? await Task.sleep(nanoseconds: 100_000_000)
            if AvatarStore.load(for: username) != nil { return }
            guard signedIn, signedInUsername == username else { return }
        }
        guard AvatarStore.load(for: username) == nil else { return }
        guard let jpeg = await DefaultAvatar.fetchJPEG(for: username) else { return }
        guard signedIn, signedInUsername == username else { return }
        guard AvatarStore.load(for: username) == nil else { return }
        AvatarStore.save(jpeg, for: username)
        await MainActor.run {
            buddyList?.reloadAvatars()
            refreshSelfBar()
        }
        try? await messaging.publishAvatar(jpeg)
    }

    private func presentAccountError(_ error: Error, title: String) {
        let short = (error as? MessagingClientError)?.message ?? error.localizedDescription
        if accountWindow == nil {
            showAccount()
        }
        account?.setError("\(short) See Error Log.")
        if errorLog == nil {
            errorLog = ErrorLogController(appearance: appearance)
        }
        errorLog?.append(title: title, body: verboseErrorText(error))
        presentErrorLog()
    }

    private func verboseErrorText(_ error: Error) -> String {
        if let client = error as? MessagingClientError {
            return client.dump
        }
        return ErrorDump.describe(error)
    }

    private func presentErrorLog() {
        if errorLog == nil {
            errorLog = ErrorLogController(appearance: appearance)
        }
        if let errorLogWindow {
            errorLogWindow.window?.makeKeyAndOrderFront(nil)
            return
        }
        guard let errorLog else { return }
        errorLog.view.removeFromSuperview()
        let window = AppWindowController(
            title: "Error Log",
            content: errorLog.view,
            appearance: appearance,
            contentSize: NSSize(width: 520, height: 360),
            minSize: NSSize(width: 320, height: 200)
        )
        window.onDidClose = { [weak self] in
            self?.errorLogWindow = nil
        }
        if let nsWindow = window.window {
            if !nsWindow.setFrameUsingName("ErrorLog") {
                positionErrorLog(nsWindow)
            }
            window.setFrameAutosaveName("ErrorLog")
            nsWindow.makeKeyAndOrderFront(nil)
        }
        errorLogWindow = window
    }

    private func positionErrorLog(_ window: NSWindow) {
        var frame = window.frame
        guard let account = accountWindow?.window?.frame else {
            window.center()
            return
        }
        frame.origin = NSPoint(x: account.maxX + 12, y: account.maxY - frame.height)
        if let screen = accountWindow?.window?.screen?.visibleFrame ?? NSScreen.main?.visibleFrame {
            frame.origin.x = min(max(frame.origin.x, screen.minX), screen.maxX - frame.width)
            frame.origin.y = min(max(frame.origin.y, screen.minY), screen.maxY - frame.height)
        }
        window.setFrame(frame, display: true)
    }

    private func performSignOut() async {
        messageIdleTimer?.invalidate()
        messageIdleTimer = nil
        autoIdleActive = false
        lastMessageAt = nil
        await messaging.disconnect()
        AccountKeychain.delete()
        signedIn = false
        signedInUsername = nil
        buddies = []
        await MainActor.run {
            conversations.values.forEach { $0.window.window?.close() }
            conversations.removeAll()
            profileWindows.values.forEach { $0.window?.close() }
            profileWindows.removeAll()
            profileContents.removeAll()
            buddyListWindow?.window?.close()
            pluginRegistry.sessionDidChange(signedIn: false)
            refreshPluginMenu()
            showAccount()
        }
    }

    private func refreshWindowMenu() {
        let items = conversations.values.map {
            (title: $0.content.buddy.displayName.rawValue, username: $0.content.buddy.username.rawValue)
        }
        .sorted { $0.title < $1.title }
        MainMenuBuilder.setConversationItems(items, target: self)
    }

    private func beginMessageIdleMonitoring() {
        lastMessageAt = Date()
        scheduleMessageIdleCheck()
    }

    private func noteMessageActivity() {
        lastMessageAt = Date()
        if autoIdleActive, AppPreferences.lastPresence == .online {
            autoIdleActive = false
            Task { await publishOnlineAfterMessageActivity() }
        }
        scheduleMessageIdleCheck()
    }

    private func scheduleMessageIdleCheck() {
        messageIdleTimer?.invalidate()
        guard signedIn, AppPreferences.lastPresence == .online else { return }
        let elapsed = lastMessageAt.map { Date().timeIntervalSince($0) } ?? 0
        let delay = max(0, Self.messageIdleInterval - elapsed)
        messageIdleTimer = Timer.scheduledTimer(withTimeInterval: delay, repeats: false) { [weak self] _ in
            Task { await self?.applyMessageIdleIfNeeded() }
        }
    }

    private func applyMessageIdleIfNeeded() async {
        guard signedIn, AppPreferences.lastPresence == .online else { return }
        guard let lastMessageAt, Date().timeIntervalSince(lastMessageAt) >= Self.messageIdleInterval else {
            scheduleMessageIdleCheck()
            return
        }
        autoIdleActive = true
        do {
            try await messaging.setPresence(.idle, statusText: AppPreferences.awayMessage)
            await MainActor.run {
                refreshSelfBar()
            }
        } catch {
            autoIdleActive = false
            scheduleMessageIdleCheck()
        }
    }

    private func publishOnlineAfterMessageActivity() async {
        guard signedIn, AppPreferences.lastPresence == .online else { return }
        do {
            try await messaging.setPresence(.online, statusText: AppPreferences.awayMessage)
            await MainActor.run {
                refreshSelfBar()
            }
        } catch {}
        scheduleMessageIdleCheck()
    }
}
