import AppKit
import AppPlugins

/// Keeps menu item closures alive and routes clicks to them.
final class PluginMenuDispatcher: NSObject {
    private final class Target: NSObject {
        let action: () -> Void

        init(action: @escaping () -> Void) {
            self.action = action
        }

        @objc func invoke(_ sender: Any?) {
            action()
        }
    }

    private var targets: [Target] = []

    func install(
        leadingItems: [NSMenuItem] = [],
        sections: [(metadata: PluginMetadata, items: [PluginMenuItem])],
        into mainMenu: NSMenu
    ) {
        targets.removeAll()

        // Skip the application menu. Its title is the app name, which is also "Bananas".
        if let existing = mainMenu.items.dropFirst().first(where: { item in
            let title = item.submenu?.title
            return title == "BananaApps" || title == "Bananas" || title == "Banana" || title == "Plugins"
        }) {
            mainMenu.removeItem(existing)
        }

        let bananasItem = NSMenuItem()
        let bananas = NSMenu(title: "BananaApps")
        let pluginItems = sections.flatMap(\.items)
        if leadingItems.isEmpty && pluginItems.isEmpty {
            let empty = NSMenuItem(title: "None", action: nil, keyEquivalent: "")
            empty.isEnabled = false
            bananas.addItem(empty)
        } else {
            for item in leadingItems {
                bananas.addItem(item)
            }
            for item in pluginItems {
                let target = Target(action: item.action)
                targets.append(target)
                let menuItem = NSMenuItem(
                    title: item.title,
                    action: #selector(Target.invoke(_:)),
                    keyEquivalent: item.keyEquivalent
                )
                menuItem.target = target
                menuItem.keyEquivalentModifierMask = item.keyEquivalentModifierMask
                bananas.addItem(menuItem)
            }
        }
        bananasItem.submenu = bananas

        if let windowIndex = mainMenu.items.firstIndex(where: { $0.submenu?.title == "Window" }) {
            mainMenu.insertItem(bananasItem, at: windowIndex)
        } else {
            mainMenu.addItem(bananasItem)
        }
    }
}
