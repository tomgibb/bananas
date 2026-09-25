import AppKit

enum IncomingSound {
    private static var current: NSSound?

    static func play() {
        let sound = NSSound(named: "receive")
            ?? url().flatMap { NSSound(contentsOf: $0, byReference: true) }
        current = sound
        sound?.play()
    }

    private static func url() -> URL? {
        let bundle = Bundle.main
        return bundle.url(forResource: "receive", withExtension: "m4a")
            ?? bundle.url(forResource: "receive", withExtension: "m4a", subdirectory: "Sounds")
    }
}
