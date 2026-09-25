import AppKit

struct BananaTimeColor: Equatable {
    let id: String
    let title: String
    let color: NSColor
    let tag: Int
}

enum BananaTimeColors {
    static let all: [BananaTimeColor] = [
        swatch("yellow", "Vibrant Yellow", hex: 0xFFE800, tag: 0),
        swatch("magenta", "Hot Magenta", hex: 0xFF2D95, tag: 1),
        swatch("cyan", "Electric Cyan", hex: 0x00E5FF, tag: 2),
        swatch("lime", "Neon Lime", hex: 0xB6FF00, tag: 3),
        swatch("orange", "Sunset Orange", hex: 0xFF6B00, tag: 4),
        swatch("ultraviolet", "Ultraviolet", hex: 0xB026FF, tag: 5),
        swatch("turquoise", "Miami Turquoise", hex: 0x00FFC8, tag: 6),
        swatch("red", "Radical Red", hex: 0xFF3131, tag: 7),
    ]

    static let `default` = all[0]

    static func color(forID identifier: String?) -> BananaTimeColor {
        guard let identifier else { return `default` }
        return all.first { $0.id == identifier } ?? `default`
    }

    static func color(forTag tag: Int) -> BananaTimeColor {
        all.first { $0.tag == tag } ?? `default`
    }

    private static func swatch(_ id: String, _ title: String, hex: UInt32, tag: Int) -> BananaTimeColor {
        BananaTimeColor(id: id, title: title, color: rgb(hex), tag: tag)
    }

    private static func rgb(_ hex: UInt32) -> NSColor {
        NSColor(
            calibratedRed: CGFloat((hex >> 16) & 0xFF) / 255,
            green: CGFloat((hex >> 8) & 0xFF) / 255,
            blue: CGFloat(hex & 0xFF) / 255,
            alpha: 1
        )
    }
}
