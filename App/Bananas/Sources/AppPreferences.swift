import ChatCore
import ChatXMPP
import CoreGraphics
import Foundation

enum AppPreferences {
    private enum Key {
        static let appearance = "appearance"
        static let showsStatusMessages = "showsStatusMessages"
        static let showsOfflineFriends = "showsOfflineFriends"
        static let showsUsernames = "showsUsernames"
        static let lastUsername = "lastUsername"
        static let displayName = "displayName"
        static let lastPresence = "lastPresence"
        static let awayMessage = "awayMessage"
        static let conversationContentWidth = "conversationContentWidth"
        static let conversationContentHeight = "conversationContentHeight"
        static let friendsContentWidth = "friendsContentWidth"
    }

    /// Default chat body size when the user has never resized a conversation.
    static let defaultConversationContentSize = CGSize(width: 472, height: 280)
    /// Default Banana/Friends window width.
    static let defaultFriendsContentWidth: CGFloat = 472

    static func registerDefaults() {
        UserDefaults.standard.register(defaults: [
            Key.appearance: Appearance.classic.rawValue,
            Key.showsStatusMessages: false,
            Key.showsOfflineFriends: true,
            Key.showsUsernames: false,
            Key.conversationContentWidth: defaultConversationContentSize.width,
            Key.conversationContentHeight: defaultConversationContentSize.height,
            Key.friendsContentWidth: defaultFriendsContentWidth,
        ])
        // Classic-only: migrate anyone still on Current.
        UserDefaults.standard.set(Appearance.classic.rawValue, forKey: Key.appearance)
        migrateLegacyConversationWindowFrames()
    }

    /// Old builds autosaved chat frames at ~380pt wide. Rewrite those to 472 so
    /// `setFrameUsingName` cannot reopen chats at the stale width.
    private static func migrateLegacyConversationWindowFrames() {
        let defaults = UserDefaults.standard
        let prefix = "NSWindow Frame Conversation."
        let targetWidth = defaultConversationContentSize.width
        for (key, value) in defaults.dictionaryRepresentation() {
            guard key.hasPrefix(prefix), let saved = value as? String else { continue }
            var parts = saved.split(separator: " ", omittingEmptySubsequences: false).map(String.init)
            guard parts.count >= 4, let width = Double(parts[2]) else { continue }
            if abs(width - 380) < 2 || abs(width - 381) < 2 {
                parts[2] = String(format: "%.0f", targetWidth)
                defaults.set(parts.joined(separator: " "), forKey: key)
            }
        }
        let storedWidth = defaults.double(forKey: Key.conversationContentWidth)
        if abs(storedWidth - 380) < 2 || abs(storedWidth - 381) < 2 {
            defaults.set(Double(targetWidth), forKey: Key.conversationContentWidth)
            defaults.set(Double(defaultConversationContentSize.height), forKey: Key.conversationContentHeight)
        }
    }

    static var endpoint: MessagingEndpoint { .production }

    static var lastUsername: String {
        get { UserDefaults.standard.string(forKey: Key.lastUsername) ?? "" }
        set { UserDefaults.standard.set(newValue, forKey: Key.lastUsername) }
    }

    /// Display name for a specific account (not shared across users on this Mac).
    static func displayName(for username: Username) -> String {
        UserDefaults.standard.string(forKey: "displayName.\(username.rawValue)") ?? ""
    }

    static func setDisplayName(_ name: String, for username: Username) {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        UserDefaults.standard.set(trimmed, forKey: "displayName.\(username.rawValue)")
        // Drop the legacy shared key so another account can't inherit this name.
        UserDefaults.standard.removeObject(forKey: Key.displayName)
    }

    /// Always Classic — Current chrome is retired.
    static var appearance: Appearance {
        get { .classic }
        set { UserDefaults.standard.set(Appearance.classic.rawValue, forKey: Key.appearance) }
    }

    static var showsStatusMessages: Bool {
        get { UserDefaults.standard.bool(forKey: Key.showsStatusMessages) }
        set { UserDefaults.standard.set(newValue, forKey: Key.showsStatusMessages) }
    }

    static var showsOfflineFriends: Bool {
        get { UserDefaults.standard.bool(forKey: Key.showsOfflineFriends) }
        set { UserDefaults.standard.set(newValue, forKey: Key.showsOfflineFriends) }
    }

    static var showsUsernames: Bool {
        get { UserDefaults.standard.bool(forKey: Key.showsUsernames) }
        set { UserDefaults.standard.set(newValue, forKey: Key.showsUsernames) }
    }

    static var lastPresence: Presence {
        get { Presence(rawValue: UserDefaults.standard.string(forKey: Key.lastPresence) ?? "") ?? .online }
        set { UserDefaults.standard.set(newValue.rawValue, forKey: Key.lastPresence) }
    }

    static var awayMessage: String {
        get { UserDefaults.standard.string(forKey: Key.awayMessage) ?? "" }
        set { UserDefaults.standard.set(newValue, forKey: Key.awayMessage) }
    }

    /// Shared chat window body size (all conversations). Defaults to 472×280.
    static var conversationContentSize: CGSize {
        get {
            let defaults = UserDefaults.standard
            let width = defaults.object(forKey: Key.conversationContentWidth) == nil
                ? defaultConversationContentSize.width
                : defaults.double(forKey: Key.conversationContentWidth)
            let height = defaults.object(forKey: Key.conversationContentHeight) == nil
                ? defaultConversationContentSize.height
                : defaults.double(forKey: Key.conversationContentHeight)
            guard width > 0, height > 0 else {
                return defaultConversationContentSize
            }
            // Pre-472 builds autosaved ~380-wide chats; treat that as unset.
            if abs(width - 380) < 2 || abs(width - 381) < 2 {
                return defaultConversationContentSize
            }
            return CGSize(width: width, height: height)
        }
        set {
            let defaults = UserDefaults.standard
            defaults.set(Double(newValue.width), forKey: Key.conversationContentWidth)
            defaults.set(Double(newValue.height), forKey: Key.conversationContentHeight)
        }
    }

    /// Banana/Friends window width. Defaults to 472; remembered after the user resizes.
    static var friendsContentWidth: CGFloat {
        get {
            let defaults = UserDefaults.standard
            if defaults.object(forKey: Key.friendsContentWidth) == nil {
                return defaultFriendsContentWidth
            }
            let width = defaults.double(forKey: Key.friendsContentWidth)
            return width > 0 ? width : defaultFriendsContentWidth
        }
        set {
            UserDefaults.standard.set(Double(newValue), forKey: Key.friendsContentWidth)
        }
    }
}
