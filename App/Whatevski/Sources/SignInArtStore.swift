import AppKit
import ChatPersistence

/// Sign-in banner fetched remotely so art can change without a new build.
enum SignInArtStore {
    static let didChange = Notification.Name("SignInArtStoreDidChange")

    private static let cacheName = "signin.png"
    private static var inFlight = false

    static var image: NSImage? {
        if let cached = NSImage(contentsOf: cacheURL) { return cached }
        return nil
    }

    static func refresh() {
        if inFlight { return }
        inFlight = true
        Task.detached {
            defer { inFlight = false }
            if let data = await download() {
                try? data.write(to: cacheURL, options: .atomic)
                await MainActor.run {
                    NotificationCenter.default.post(name: didChange, object: nil)
                }
            }
        }
    }

    private static func download() async -> Data? {
        for url in candidateURLs {
            if let data = await fetch(url) { return data }
        }
        return nil
    }

    private static var candidateURLs: [URL] {
        [
            URL(string: "https://gib.by/signin.png")!,
            URL(string: "https://gib.by/signin.gif")!,
        ]
    }

    private static func fetch(_ url: URL) async -> Data? {
        var request = URLRequest(url: url)
        request.timeoutInterval = 5
        request.cachePolicy = .reloadIgnoringLocalCacheData
        guard let (data, response) = try? await URLSession.shared.data(for: request),
              let http = response as? HTTPURLResponse,
              (200..<300).contains(http.statusCode),
              NSImage(data: data) != nil else {
            return nil
        }
        return data
    }

    private static var cacheURL: URL {
        ApplicationSupportRoot.url.appendingPathComponent(cacheName)
    }
}
