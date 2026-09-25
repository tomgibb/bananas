import Foundation

/// A link harvested from the live page's navigation chrome (not the article body).
public struct BoatNavLink: Sendable, Equatable, Hashable, Codable, Identifiable {
    public var title: String
    public var url: String

    public var id: String { url + "\n" + title }

    public init(title: String, url: String) {
        self.title = title
        self.url = url
    }
}
