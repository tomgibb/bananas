import Foundation

public struct DisplayName: Hashable, Sendable, RawRepresentable, CustomStringConvertible {
    public let rawValue: String
    public var description: String { rawValue }

    public static let maxLength = 40

    public init?(rawValue: String) {
        let trimmed = rawValue.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, trimmed.count <= Self.maxLength else { return nil }
        guard trimmed.unicodeScalars.allSatisfy({ !CharacterSet.controlCharacters.contains($0) }) else { return nil }
        self.rawValue = trimmed
    }

    public init?(_ rawValue: String) {
        self.init(rawValue: rawValue)
    }

    public static let fallback = DisplayName(rawValue: "Friend")!

    /// Visible name for a friend. Hostnames and addresses never appear.
    public static func visibleName(nickname: String?, username: Username) -> DisplayName {
        if let nickname {
            let cleaned = strippingHost(nickname)
            if !cleaned.isEmpty, let name = DisplayName(cleaned) {
                return name
            }
        }
        return DisplayName(username.rawValue) ?? .fallback
    }

    public static func strippingHost(_ value: String) -> String {
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let at = trimmed.firstIndex(of: "@") else { return trimmed }
        let host = trimmed[trimmed.index(after: at)...]
        guard host.contains(".") || host.contains(":") else { return trimmed }
        return String(trimmed[..<at])
    }
}
