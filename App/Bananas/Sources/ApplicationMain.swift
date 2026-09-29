import AppKit

@main
enum BananasMain {
    static func main() {
        AppPreferences.registerDefaults()
        let app = NSApplication.shared
        let delegate = AppDelegate()
        app.delegate = delegate
        app.setActivationPolicy(.regular)
        app.run()
    }
}

