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
}
