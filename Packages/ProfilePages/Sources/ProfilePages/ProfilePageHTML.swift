import ChatCore
import ClassicUI
import Foundation

public struct ProfileFriendDisplay: Hashable, Sendable {
    public var username: Username
    public var displayName: DisplayName
    public var avatarJPEG: Data?

    public init(username: Username, displayName: DisplayName, avatarJPEG: Data? = nil) {
        self.username = username
        self.displayName = displayName
        self.avatarJPEG = avatarJPEG
    }
}

/// Renders the portable stock HTML shell for in-app WKWebView or a future public host.
public enum ProfilePageHTML {
    public struct Context: Sendable {
        public var username: Username
        public var displayName: DisplayName
        public var profile: UserProfile
        public var friends: [ProfileFriendDisplay]
        public var avatarJPEG: Data?
        /// When false (own page), Add / Chat render disabled.
        public var canAdd: Bool
        public var canChat: Bool

        public init(
            username: Username,
            displayName: DisplayName,
            profile: UserProfile,
            friends: [ProfileFriendDisplay],
            avatarJPEG: Data? = nil,
            friendshipLine: String = "",
            canAdd: Bool = false,
            canChat: Bool = false
        ) {
            self.username = username
            self.displayName = displayName
            self.profile = profile
            self.friends = friends
            self.avatarJPEG = avatarJPEG
            _ = friendshipLine
            self.canAdd = canAdd
            self.canChat = canChat
        }
    }

    /// Base URL so `@font-face` can load profile fonts from ClassicUI resources.
    public static var fontBaseURL: URL? {
        ClassicResources.resourceDirectoryURL
    }

    public static func render(_ context: Context) -> String {
        var template = loadTemplate()
        let profile = context.profile.clamped()
        let display = ProfileSanitizer.plainText(context.displayName.rawValue, maxLength: DisplayName.maxLength)
        let about = ProfileSanitizer.plainText(profile.about, maxLength: UserProfile.aboutMaxLength)
        let moodRaw = profile.mood.trimmingCharacters(in: .whitespacesAndNewlines)
        let mood = moodRaw.isEmpty
            ? ""
            : "\"\(ProfileSanitizer.plainText(moodRaw, maxLength: UserProfile.moodMaxLength))\""
        let locationRaw = profile.location.trimmingCharacters(in: .whitespacesAndNewlines)
        let location = locationRaw.isEmpty
            ? ""
            : ProfileSanitizer.plainText(locationRaw, maxLength: UserProfile.locationMaxLength)

        let avatarURL: String
        if let jpeg = context.avatarJPEG, !jpeg.isEmpty {
            avatarURL = "data:image/jpeg;base64,\(jpeg.base64EncodedString())"
        } else {
            avatarURL = ""
        }

        let columns = 3
        let slots = UserProfile.topFriendsMaxCount
        var cells: [String] = []
        var usedFallbackHues: [Int] = []
        for friend in context.friends.prefix(slots) {
            let name = ProfileSanitizer.plainText(friend.displayName.rawValue, maxLength: DisplayName.maxLength)
            let thumb: String
            if let jpeg = friend.avatarJPEG, !jpeg.isEmpty {
                thumb = "<img class=\"friend-thumb\" alt=\"SPLIT-PROFILE\" src=\"data:image/jpeg;base64,\(jpeg.base64EncodedString())\">"
            } else {
                let initial = ProfileSanitizer.plainText(
                    Self.friendInitial(from: friend.displayName.rawValue),
                    maxLength: DisplayName.maxLength
                )
                let color = Self.friendFallbackColor(
                    seed: "\(friend.username.rawValue)\0\(friend.displayName.rawValue)",
                    usedHues: &usedFallbackHues
                )
                thumb = "<div class=\"friend-thumb friend-thumb-fallback pixelta\" style=\"background: \(color)\">\(initial)</div>"
            }
            let href = "split-profile://chat?user=\(friend.username.rawValue)"
            cells.append(
                "<td align=\"center\" valign=\"top\"><a class=\"friend-tile\" href=\"\(href)\" data-username=\"\(friend.username.rawValue)\">\(thumb)<div class=\"friend-name\">\(name)</div></a></td>"
            )
        }
        while cells.count < slots {
            cells.append(
                "<td align=\"center\" valign=\"top\" class=\"blank-friend\"><div class=\"blank-friend-avatar\"></div><div class=\"blank-friend-name\"></div></td>"
            )
        }
        var rows = ""
        for i in stride(from: 0, to: cells.count, by: columns) {
            let slice = cells[i..<min(i + columns, cells.count)].joined()
            rows += "<tr>\(slice)</tr>"
        }
        let friendsHTML = "<table class=\"friends-table\" width=\"100%\" border=\"0\" cellpadding=\"6\" cellspacing=\"0\">\(rows)</table>"

        let actions = actionButtonsHTML(canAdd: context.canAdd, canChat: context.canChat)

        let replacements: [(String, String)] = [
            ("{{TITLE}}", display),
            ("{{PAGE_BG}}", "#dddddd"),
            ("{{USER_CSS}}", ProfileSanitizer.css(profile.css)),
            ("{{AVATAR}}", avatarURL),
            ("{{DISPLAY_NAME}}", display),
            ("{{MOOD}}", mood),
            ("{{LOCATION}}", location),
            ("{{ACTIONS}}", actions),
            ("{{ABOUT}}", about),
            ("{{LINK_COLOR}}", ProfilePageCSS.overrides(from: profile.css).linkColor.cssClass),
            ("{{LINK_1_NAME}}", Self.linkName(profile.linkPair)),
            ("{{LINK_1_URL}}", Self.linkURL(profile.linkPair)),
            ("{{LINK_2_NAME}}", Self.linkName(profile.linkPair2)),
            ("{{LINK_2_URL}}", Self.linkURL(profile.linkPair2)),
            ("{{FRIENDS}}", friendsHTML),
            ("{{BODY_HTML}}", ProfileSanitizer.bodyHTML(profile.bodyHtml)),
        ]
        template = resolveConditionals(in: template, replacements: replacements)
        for (token, value) in replacements {
            template = template.replacingOccurrences(of: token, with: value)
        }
        return template
    }

    /// Keeps `<!--IF:TOKEN-->…<!--ENDIF-->` sections only when `{{TOKEN}}` has a
    /// non-blank value, so rows for empty fields drop out instead of rendering
    /// an empty cell. Innermost sections resolve first, so nesting works.
    private static func resolveConditionals(
        in template: String,
        replacements: [(String, String)]
    ) -> String {
        var values: [String: String] = [:]
        for (token, value) in replacements {
            values[String(token.dropFirst(2).dropLast(2))] = value
        }
        var result = template
        while let close = result.range(of: "<!--ENDIF-->"),
              let openStart = result.range(
                  of: "<!--IF:",
                  options: .backwards,
                  range: result.startIndex..<close.lowerBound
              ),
              let openEnd = result.range(of: "-->", range: openStart.upperBound..<close.lowerBound) {
            let name = result[openStart.upperBound..<openEnd.lowerBound]
                .trimmingCharacters(in: .whitespacesAndNewlines)
            let body = String(result[openEnd.upperBound..<close.lowerBound])
            let isFilled = !(values[name] ?? "")
                .trimmingCharacters(in: .whitespacesAndNewlines)
                .isEmpty
            result.replaceSubrange(openStart.lowerBound..<close.upperBound, with: isFilled ? body : "")
        }
        return result
    }

    private static func friendInitial(from name: String) -> String {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let first = trimmed.first else { return "?" }
        return String(first).uppercased()
    }

    /// Picks a saturated hue from `seed`, then walks the color wheel so two
    /// pic-less friends on the same page never land on the same (or nearby) color.
    private static func friendFallbackColor(seed: String, usedHues: inout [Int]) -> String {
        var hash: UInt64 = 5381
        for byte in seed.utf8 {
            hash = hash &* 33 &+ UInt64(byte)
        }
        var hue = Int(hash % 360)
        let minSeparation = 48
        for _ in 0..<360 {
            if usedHues.allSatisfy({ circularHueDistance($0, hue) >= minSeparation }) {
                break
            }
            hue = (hue + 137) % 360
        }
        usedHues.append(hue)
        return "hsl(\(hue), 72%, 52%)"
    }

    private static func circularHueDistance(_ a: Int, _ b: Int) -> Int {
        let delta = abs(a - b) % 360
        return min(delta, 360 - delta)
    }

    private static func actionButtonsHTML(canAdd: Bool, canChat: Bool) -> String {
        func button(title: String, action: String, enabled: Bool) -> String {
            if enabled {
                return "<a class=\"action\" href=\"split-profile://\(action)\">\(title)</a>"
            }
            return "<span class=\"action disabled\">\(title)</span>"
        }
        return button(title: "Add", action: "add", enabled: canAdd)
            + button(title: "Chat", action: "chat", enabled: canChat)
    }

    private static func linkName(_ pair: UserProfile.LinkPair) -> String {
        guard case .complete(_, let name) = pair else { return "" }
        return ProfileSanitizer.plainText(name, maxLength: UserProfile.linkNameMaxLength)
    }

    private static func linkURL(_ pair: UserProfile.LinkPair) -> String {
        guard case .complete(let url, _) = pair else { return "" }
        return ProfileSanitizer.plainText(url, maxLength: UserProfile.linkURLMaxLength)
    }

    private static func loadTemplate() -> String {
        #if DEBUG
        let sourceURL = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .appendingPathComponent("Resources/profile.html")
        if let text = try? String(contentsOf: sourceURL, encoding: .utf8), !text.isEmpty {
            return text
        }
        #endif
        if let url = Bundle.module.url(forResource: "profile", withExtension: "html"),
           let text = try? String(contentsOf: url, encoding: .utf8) {
            return text
        }
        return minimalFallbackTemplate
    }

    private static let minimalFallbackTemplate = """
    <html><head><title>{{TITLE}}</title>
    <style>
    @font-face{font-family:"Pixelta";src:url("Pixelta.ttf") format("truetype")}
    @font-face{font-family:"Antilag";src:url("Antilag.ttf") format("truetype")}
    @font-face{font-family:"BananaNeue";src:url("BananaNeue-Regular.otf") format("opentype");font-weight:normal}
    @font-face{font-family:"BananaNeue";src:url("BananaNeue-Bold.otf") format("opentype");font-weight:bold}
    @font-face{font-family:"DigiGroteskBoldCondensed";src:url("DigiGroteskBoldCondensed.ttf") format("truetype")}
    body{-webkit-font-smoothing:none}
    .pixelta{font-family:"Pixelta",monospace;font-weight:normal;letter-spacing:0.05em}
    .antilag{font-family:"Antilag",sans-serif;font-weight:normal}
    .charcoal{font-family:"Charcoal",sans-serif;font-weight:normal}
    .banananeue{font-family:"BananaNeue",sans-serif;font-weight:normal}
    .banananeue-bold{font-family:"BananaNeue",sans-serif;font-weight:bold}
    .digigrotesk{font-family:"DigiGroteskBoldCondensed",sans-serif;font-weight:normal;letter-spacing:-0.19rem}
    .terminus{font-family:"Terminus",monospace;font-weight:normal}
    h1{font-size:42px;font-weight:900;letter-spacing:-0.29rem}
    h6{font-size:16px}
    .profile-link{text-decoration:underline}
    .profile-link.dark{color:#0051ff}
    .profile-link.light{color:#99ccff}
    </style>
    <style id="user-css">{{USER_CSS}}</style></head>
    <body bgcolor="{{PAGE_BG}}" text="#262626" link="#262626" vlink="#262626">
    <center>
    <table width="400" border="0" cellspacing="20" cellpadding="0">
    <tr>
    <td width="75" valign="middle" align="center"><img src="{{AVATAR}}" width="75" height="75" border="1" alt=""></td>
    <td valign="middle" align="left"><h1 class="pixelta">{{DISPLAY_NAME}}</h1>{{MOOD}} {{LOCATION}}<p>{{ACTIONS}}</td>
    </tr>
    <!--IF:ABOUT--><tr><td colspan="2" align="left"><h6 class="pixelta">Bio</h6>{{ABOUT}}</td></tr><!--ENDIF-->
    <tr><td colspan="2" align="center" class="pixelta text-lg"><a class="profile-link {{LINK_COLOR}}" href="{{LINK_1_URL}}">{{LINK_1_NAME}}</a> <a class="profile-link {{LINK_COLOR}}" href="{{LINK_2_URL}}">{{LINK_2_NAME}}</a></td></tr>
    <tr><td colspan="2" align="left"><h6 class="pixelta">Friends</h6>{{FRIENDS}}</td></tr>
    </table>
    </center>
    </body></html>
    """
}
