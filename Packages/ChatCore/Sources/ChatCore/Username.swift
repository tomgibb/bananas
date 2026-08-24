import Foundation

public enum UsernameValidation: Equatable, Sendable {
    case valid(Username)
    case empty
    case tooShort
    case tooLong
    case invalidGrammar
    case reserved
}

public struct Username: Hashable, Sendable, RawRepresentable, CustomStringConvertible {
    public let rawValue: String

    public var description: String { rawValue }

    public init?(rawValue: String) {
        switch Username.validate(rawValue) {
        case .valid(let username):
            self = username
        default:
            return nil
        }
    }

    public init?(_ rawValue: String) {
        self.init(rawValue: rawValue)
    }

    public static func canonicalize(_ input: String) -> String {
        input.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    }

    public static func validate(_ input: String) -> UsernameValidation {
        let canonical = canonicalize(input)
        if canonical.isEmpty { return .empty }
        if canonical.count < UsernameRules.minLength { return .tooShort }
        if canonical.count > UsernameRules.maxLength { return .tooLong }
        if UsernameRules.reserved.contains(canonical) { return .reserved }
        guard canonical.range(of: UsernameRules.pattern, options: .regularExpression) != nil else {
            return .invalidGrammar
        }
        return .valid(Username(validated: canonical))
    }

    fileprivate init(validated: String) {
        self.rawValue = validated
    }
}

public enum UsernameRules {
    public static let minLength = 3
    public static let maxLength = 20
    public static let pattern = "^[a-z][a-z0-9_]{2,19}$"
    public static let reserved: Set<String> = [
        "admin",
        "administrator",
        "support",
        "help",
        "postmaster",
        "root",
        "www",
        "system",
        "server",
        "xmpp",
        "conference",
        "buddy",
        "official",
    ]
}
