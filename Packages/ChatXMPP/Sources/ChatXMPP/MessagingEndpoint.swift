import Foundation

/// Compiled-in XMPP host. Friends talk on this domain.
public struct MessagingEndpoint: Hashable, Sendable {
    public var host: String
    public var port: UInt16
    public var domain: String
    public var trustSelfSignedCertificates: Bool

    public init(
        host: String,
        port: UInt16 = 5222,
        domain: String,
        trustSelfSignedCertificates: Bool
    ) {
        self.host = host
        self.port = port
        self.domain = domain
        self.trustSelfSignedCertificates = trustSelfSignedCertificates
    }

    public static let production = MessagingEndpoint(
        host: "buttle.me",
        port: 5222,
        domain: "buttle.me",
        trustSelfSignedCertificates: false
    )

    public static let localDevelopment = MessagingEndpoint(
        host: "localhost",
        port: 5222,
        domain: "localhost",
        trustSelfSignedCertificates: true
    )

    public static func host(_ host: String) -> MessagingEndpoint {
        let trimmed = host.trimmingCharacters(in: .whitespacesAndNewlines)
        let name = trimmed.isEmpty ? production.host : trimmed
        let loopback = name == "localhost" || name == "127.0.0.1"
        return MessagingEndpoint(
            host: name,
            port: 5222,
            domain: name,
            trustSelfSignedCertificates: loopback
        )
    }
}
