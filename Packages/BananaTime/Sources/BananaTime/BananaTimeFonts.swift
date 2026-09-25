import AppKit
import CoreText
import Foundation

enum BananaTimeFonts {
    private static let registration: Void = {
        guard let url = Bundle.module.url(forResource: "Digital-7", withExtension: "ttf") else {
            return
        }
        CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil)
    }()

    static func digital7(ofSize size: CGFloat) -> NSFont {
        _ = registration
        return NSFont(name: "Digital-7", size: size)
            ?? NSFont.monospacedDigitSystemFont(ofSize: size, weight: .regular)
    }
}
