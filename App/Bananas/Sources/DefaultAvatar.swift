import AppKit
import ChatCore
import Foundation

/// DiceBear glass defaults when a user has no vCard / local avatar yet.
enum DefaultAvatar {
    static func fetchJPEG(for username: Username) async -> Data? {
        var components = URLComponents(string: "https://api.dicebear.com/9.x/glass/png")!
        components.queryItems = [
            URLQueryItem(name: "seed", value: username.rawValue),
            URLQueryItem(name: "size", value: "128"),
        ]
        guard let url = components.url else { return nil }

        var request = URLRequest(url: url)
        request.timeoutInterval = 8
        request.cachePolicy = .returnCacheDataElseLoad

        guard let (data, response) = try? await URLSession.shared.data(for: request),
              let http = response as? HTTPURLResponse,
              (200..<300).contains(http.statusCode),
              let image = NSImage(data: data) else {
            return nil
        }
        return AvatarStore.jpeg(from: image)
    }
}
