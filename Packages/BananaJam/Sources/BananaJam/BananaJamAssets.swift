import AppKit
import Foundation

/// Bundled BananaJam art loaded through SwiftPM `Bundle.module`.
enum BananaJamAssets {
    static func image(named name: String, subdirectory: String) -> NSImage? {
        if let url = Bundle.module.url(forResource: name, withExtension: "png", subdirectory: subdirectory) {
            return NSImage(contentsOf: url)
        }
        // Flat fallback if SPM flattens processed resources.
        if let url = Bundle.module.url(forResource: name, withExtension: "png") {
            return NSImage(contentsOf: url)
        }
        return Bundle.module.image(forResource: name)
    }

    static var faceplate: NSImage? {
        image(named: "bananajam_retro_synth_panel", subdirectory: "Faceplate")
    }

    static var controlSprites: NSImage? {
        image(named: "1990s_drum_machine_ui_sprite_sheet", subdirectory: "Controls")
    }

    static var keyboardSprites: NSImage? {
        image(named: "vintage_synth_keyboard_key_sprites", subdirectory: "Keyboard")
    }

    /// Development registration guide only — not drawn in the live UI.
    static var blueprint: NSImage? {
        image(named: "bananajam_synth_ui_blueprint", subdirectory: "Reference")
    }
}
