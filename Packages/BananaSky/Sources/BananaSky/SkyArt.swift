import AppKit

enum SkyArt {
    static func image(for condition: SkyCondition) -> NSImage? {
        guard let url = Bundle.module.url(forResource: condition.gifName, withExtension: "gif") else {
            return nil
        }
        return NSImage(contentsOf: url)
    }
}
