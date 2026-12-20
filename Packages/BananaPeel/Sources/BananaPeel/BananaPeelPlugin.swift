import AppKit
import AppPlugins
import ChatCore
import ClassicUI
import CoreText
import Foundation

/// BananaPeel — list palette and Mac OS 9 Control Strip for Friends and other plugins.
public final class BananaPeelPlugin: AppPlugin {
    public static let pluginID = "bananapeel"
    private static let stripVisibleKey = "stripVisible"
    private static let presentationKey = "presentation"
    private static let legacyMigratedKey = "legacyStateMigrated"
    private static let paletteAutosaveName = "BananaPeel.Plain"

    private enum Presentation: String {
        case palette
        case strip
    }

    public let metadata = PluginMetadata(
        id: pluginID,
        name: "BananaControlStrip",
        version: "1.0",
        summary: "A Mac OS 9 Control Strip for Friends and every Banana plugin."
    )

    private weak var host: (any PluginHost)?
    private var strip: ControlStripController?
    private var palette: PeelPaletteController?

    public init() {}

    public func activate(host: any PluginHost) {
        self.host = host
        migrateLegacyState()
        restoreIfNeeded()
    }

    public func deactivate() {
        hidePeel(persist: false)
        host = nil
    }

    public func sessionDidChange(signedIn: Bool) {
        if signedIn {
            restoreIfNeeded()
        } else {
            hidePeel(persist: false)
        }
    }

    public func menuItems(host: any PluginHost) -> [PluginMenuItem] {
        var items = [
            PluginMenuItem(
                title: "BananaControlStrip",
                keyEquivalent: "e",
                keyEquivalentModifierMask: [.command, .shift]
            ) { [weak self] in
                self?.togglePeel()
            },
        ]
        if host.signedInUsername?.rawValue == "tom" {
            items.append(
                PluginMenuItem(
                    title: "Calibrate BananaControlStrip",
                    keyEquivalent: "",
                    keyEquivalentModifierMask: []
                ) { [weak self] in
                    self?.openCalibrator()
                }
            )
        }
        return items
    }

    private var isShowing: Bool {
        strip?.isVisible == true || isPaletteVisible
    }

    private var isPaletteVisible: Bool {
        host?.isWindowVisible(pluginID: metadata.id, autosaveName: Self.paletteAutosaveName) == true
    }

    private var presentation: Presentation {
        guard let name = signedInName,
              let raw = host?.defaults(forPluginID: metadata.id).string(forKey: presentationKey(for: name)),
              let value = Presentation(rawValue: raw)
        else { return .palette }
        return value
    }

    /// Peel open/closed state used to be one pair of keys for the whole Mac.
    /// Attach that pair to whoever last signed in, then leave every other account alone.
    private func migrateLegacyState() {
        guard let host else { return }
        let defaults = host.defaults(forPluginID: metadata.id)
        guard defaults.object(forKey: Self.legacyMigratedKey) == nil else { return }
        let owner = UserDefaults.standard.string(forKey: "lastUsername") ?? ""
        if !owner.isEmpty {
            if let saved = defaults.string(forKey: Self.presentationKey) {
                defaults.set(saved, forKey: presentationKey(for: owner))
            }
            if defaults.object(forKey: Self.stripVisibleKey) != nil {
                defaults.set(defaults.bool(forKey: Self.stripVisibleKey), forKey: visibleKey(for: owner))
            }
        }
        defaults.set(true, forKey: Self.legacyMigratedKey)
    }

    /// First sign-in for this account opens the palette. Later sessions restore
    /// whatever that account last left open.
    private func restoreIfNeeded() {
        guard let host, let name = signedInName else { return }
        let defaults = host.defaults(forPluginID: metadata.id)
        let hasPresentation = defaults.string(forKey: presentationKey(for: name)) != nil
        let hasVisible = defaults.object(forKey: visibleKey(for: name)) != nil

        if !hasPresentation && !hasVisible {
            setPresentation(.palette)
            showPalette()
        } else if !hasPresentation && defaults.bool(forKey: visibleKey(for: name)) {
            setPresentation(.strip)
            showStrip()
        } else if defaults.bool(forKey: visibleKey(for: name)) {
            showCurrentPresentation()
        }
    }

    private var signedInName: String? {
        host?.signedInUsername?.rawValue
    }

    private func presentationKey(for username: String) -> String {
        "\(Self.presentationKey).\(username)"
    }

    private func visibleKey(for username: String) -> String {
        "\(Self.stripVisibleKey).\(username)"
    }

    private func togglePeel() {
        if isShowing {
            hidePeel(persist: true)
        } else {
            showCurrentPresentation()
        }
    }

    private func showCurrentPresentation() {
        switch presentation {
        case .palette:
            showPalette()
        case .strip:
            showStrip()
        }
    }

    private func showPalette() {
        guard let host, host.signedInUsername != nil else { return }
        hideStrip(persist: false)
        setPresentation(.palette)

        let launches = host.otherPluginLaunches(excluding: Self.pluginID)
        let friends = PeelPaletteController.friendsRow { [weak host] in
            host?.showFriends()
        }

        if isPaletteVisible {
            palette?.reload(friends: friends, launches: launches)
            let size = palette?.fittedSize ?? PeelPaletteController.size(forRowCount: 1)
            host.setWindowBodySize(
                pluginID: metadata.id,
                autosaveName: Self.paletteAutosaveName,
                size: size,
                minimumSize: size,
                locksHeight: false
            )
            host.orderFrontWindow(pluginID: metadata.id, autosaveName: Self.paletteAutosaveName)
            setStripVisible(true)
            return
        }

        let controller = PeelPaletteController(appearance: host.appearance)
        controller.reload(friends: friends, launches: launches)
        palette = controller
        let size = controller.fittedSize
        host.presentWindow(
            pluginID: metadata.id,
            title: "Bananas",
            content: controller,
            contentSize: size,
            minSize: size,
            autosaveName: Self.paletteAutosaveName,
            isResizable: false,
            onDidClose: { [weak self] in
                self?.palette = nil
                self?.setStripVisible(false)
            },
            onCollapse: { [weak self] in
                DispatchQueue.main.async {
                    self?.dockToStrip()
                }
                return true
            }
        )
        host.setWindowBodySize(
            pluginID: metadata.id,
            autosaveName: Self.paletteAutosaveName,
            size: size,
            minimumSize: size,
            locksHeight: false
        )
        setStripVisible(true)
    }

    private func dockToStrip() {
        setPresentation(.strip)
        if let host {
            host.dismissWindow(pluginID: metadata.id, autosaveName: Self.paletteAutosaveName)
        }
        palette = nil
        if !showStrip() {
            setPresentation(.palette)
            showPalette()
        }
    }

    @discardableResult
    private func showStrip() -> Bool {
        guard let host, host.signedInUsername != nil else { return false }
        if !ControlStripArt.hasStripPlate {
            NSLog("[BananaPeel] Add Resources/strip.png before enabling the strip.")
            if presentation == .strip {
                setStripVisible(false)
            }
            return false
        }
        if strip != nil {
            _ = strip?.orderFront()
            setStripVisible(true)
            return true
        }
        let controller = makeStripController(host: host)
        strip = controller
        if controller.orderFront() {
            setPresentation(.strip)
            setStripVisible(true)
            return true
        }
        strip = nil
        setStripVisible(false)
        return false
    }

    private func expandToPalette() {
        hideStrip(persist: false)
        showPalette()
    }

    private func openCalibrator() {
        if strip == nil {
            guard let host, ControlStripArt.hasStripPlate else {
                NSLog("[BananaPeel] Add Resources/strip.png before calibrating.")
                return
            }
            strip = makeStripController(host: host)
        }
        strip?.openCalibrator()
    }

    private func makeStripController(host: any PluginHost) -> ControlStripController {
        ControlStripController(
            defaults: host.defaults(forPluginID: metadata.id),
            onShowFriends: { [weak host] in
                host?.showFriends()
            },
            launchesProvider: { [weak host] in
                host?.otherPluginLaunches(excluding: Self.pluginID) ?? []
            },
            onExpandToPalette: { [weak self] in
                self?.expandToPalette()
            }
        )
    }

    private func hidePeel(persist: Bool) {
        hideStrip(persist: false)
        if let host, isPaletteVisible {
            host.dismissWindow(pluginID: metadata.id, autosaveName: Self.paletteAutosaveName)
        }
        palette = nil
        if persist {
            setStripVisible(false)
        }
    }

    private func hideStrip(persist: Bool) {
        strip?.orderOut()
        strip = nil
        if persist {
            setStripVisible(false)
        }
    }

    private func setPresentation(_ presentation: Presentation) {
        guard let name = signedInName else { return }
        host?.defaults(forPluginID: metadata.id).set(presentation.rawValue, forKey: presentationKey(for: name))
    }

    private func setStripVisible(_ visible: Bool) {
        guard let name = signedInName else { return }
        host?.defaults(forPluginID: metadata.id).set(visible, forKey: visibleKey(for: name))
    }
}

/// Palette chrome. Change `actionFillHex` to restyle the pressed / highlighted row.
enum PeelPaletteStyle {
    /// Pressed / selected row fill (`#RRGGBB` or `RRGGBB`).
    static var actionFillHex = "#333399"
    static let rowFillHex = "#F0F0F0"
    static let ruleHex = "#D0D0D0"

    static var actionFill: NSColor { color(from: actionFillHex) ?? ClassicColors.rgb(0x33, 0x33, 0x99) }
    static var rowFill: NSColor { color(from: rowFillHex) ?? ClassicColors.rgb(0xF0, 0xF0, 0xF0) }
    static var rule: NSColor { color(from: ruleHex) ?? ClassicColors.rgb(0xD0, 0xD0, 0xD0) }

    static func color(from hex: String) -> NSColor? {
        var raw = hex.trimmingCharacters(in: .whitespacesAndNewlines)
        if raw.hasPrefix("#") { raw.removeFirst() }
        guard raw.count == 6, let value = UInt32(raw, radix: 16) else { return nil }
        return NSColor(
            calibratedRed: CGFloat((value >> 16) & 0xFF) / 255,
            green: CGFloat((value >> 8) & 0xFF) / 255,
            blue: CGFloat(value & 0xFF) / 255,
            alpha: 1
        )
    }
}

/// Centered BananaPeel launcher: icon + title rows hugging the widest title.
final class PeelPaletteController: NSViewController, NSTableViewDataSource, NSTableViewDelegate, PluginContentControlling {
    struct Row {
        let id: String
        let title: String
        let icon: NSImage?
        let action: () -> Void
    }

    static let tileHeight: CGFloat = 28
    static let iconSize: CGFloat = 16
    static let edgeInset: CGFloat = 4
    static let iconGap: CGFloat = 6
    static let titleFont = ClassicTypography.charcoal(ofSize: 12)

    static func size(forRowCount count: Int) -> NSSize {
        NSSize(width: 180, height: CGFloat(max(count, 1)) * tileHeight)
    }

    var fittedSize: NSSize {
        let widest = rows.map(\.title).map(Self.titleWidth).max() ?? Self.titleWidth("BananaBrowse")
        let body = Self.edgeInset + Self.iconSize + Self.iconGap + widest + Self.edgeInset
        let chrome = appearance == .classic ? ClassicMetrics.standard.windowFrameWidth * 2 : 0
        return NSSize(
            width: (body + chrome).rounded(.up),
            height: CGFloat(max(rows.count, 1)) * Self.tileHeight
        )
    }

    private static func titleWidth(_ title: String) -> CGFloat {
        let attributed = NSAttributedString(string: title, attributes: [.font: titleFont])
        let line = CTLineCreateWithAttributedString(attributed)
        let measured = ceil(CTLineGetTypographicBounds(line, nil, nil, nil))
        return max(measured, CGFloat(title.count) * 8)
    }

    /// Menu titles sometimes carry ellipses or versions; keep the tile label short.
    private static func compactTitle(_ title: String) -> String {
        var text = title.replacingOccurrences(of: "…", with: "")
        if let range = text.range(of: #"\s+\d+(\.\d+)*$"#, options: .regularExpression) {
            text.removeSubrange(range)
        }
        return text.trimmingCharacters(in: .whitespaces)
    }

    private var appearance: Appearance
    private var rows: [Row] = []
    private let table = NSTableView()

    init(appearance: Appearance) {
        self.appearance = appearance
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func reload(friends: Row, launches: [PluginLaunch]) {
        rows = [friends] + launches.map { launch in
            Row(
                id: launch.id,
                title: Self.compactTitle(launch.title),
                icon: Self.icon(forID: launch.id, title: launch.title),
                action: launch.action
            )
        }
        table.reloadData()
        table.deselectAll(nil)
    }

    func applyAppearance(_ appearance: Appearance) {
        self.appearance = appearance
        applyChrome()
        table.reloadData()
    }

    override func loadView() {
        let root = NSView(frame: NSRect(origin: .zero, size: fittedSize))
        table.headerView = nil
        table.allowsMultipleSelection = false
        table.allowsEmptySelection = true
        table.style = .plain
        table.rowSizeStyle = .custom
        table.rowHeight = Self.tileHeight
        table.intercellSpacing = .zero
        table.columnAutoresizingStyle = .lastColumnOnlyAutoresizingStyle
        let column = NSTableColumn(identifier: NSUserInterfaceItemIdentifier("app"))
        column.resizingMask = .autoresizingMask
        table.addTableColumn(column)
        table.dataSource = self
        table.delegate = self
        table.target = self
        table.action = #selector(launchClicked)
        table.translatesAutoresizingMaskIntoConstraints = false
        root.addSubview(table)
        NSLayoutConstraint.activate([
            table.leadingAnchor.constraint(equalTo: root.leadingAnchor),
            table.trailingAnchor.constraint(equalTo: root.trailingAnchor),
            table.topAnchor.constraint(equalTo: root.topAnchor),
            table.bottomAnchor.constraint(equalTo: root.bottomAnchor),
        ])
        view = root
        applyChrome()
    }

    override func viewDidLayout() {
        super.viewDidLayout()
        table.sizeLastColumnToFit()
    }

    override var acceptsFirstResponder: Bool { true }

    override func keyDown(with event: NSEvent) {
        switch event.keyCode {
        case 36, 76:
            launchRow(table.selectedRow)
        default:
            super.keyDown(with: event)
        }
    }

    func numberOfRows(in tableView: NSTableView) -> Int { rows.count }

    func tableView(_ tableView: NSTableView, heightOfRow row: Int) -> CGFloat {
        Self.tileHeight
    }

    func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView? {
        let cell = tableView.makeView(
            withIdentifier: PeelPaletteTileView.reuseID,
            owner: self
        ) as? PeelPaletteTileView ?? PeelPaletteTileView()
        cell.configure(
            row: rows[row],
            appearance: appearance,
            selected: tableView.selectedRow == row,
            drawsRule: row < rows.count - 1
        )
        return cell
    }

    func tableView(_ tableView: NSTableView, rowViewForRow row: Int) -> NSTableRowView? {
        PeelPaletteRowView()
    }

    func tableViewSelectionDidChange(_ notification: Notification) {
        table.enumerateAvailableRowViews { rowView, row in
            guard let cell = rowView.view(atColumn: 0) as? PeelPaletteTileView else { return }
            cell.applySelection(selected: rowView.isSelected, appearance: appearance)
        }
    }

    @objc private func launchClicked() {
        launchRow(table.clickedRow)
    }

    private func launchRow(_ row: Int) {
        guard rows.indices.contains(row) else { return }
        rows[row].action()
        table.deselectAll(nil)
    }

    private func applyChrome() {
        table.backgroundColor = PeelPaletteStyle.rowFill
        table.gridStyleMask = []
        table.selectionHighlightStyle = .regular
    }

    static func friendsRow(action: @escaping () -> Void) -> Row {
        Row(
            id: "friends",
            title: compactTitle("BananaChat"),
            icon: icon(forID: "friends", title: "BananaChat"),
            action: action
        )
    }

    private static func icon(forID id: String, title: String, fallback: NSImage? = nil) -> NSImage {
        if let url = Bundle.module.url(forResource: id, withExtension: "png", subdirectory: "Icons"),
           let image = NSImage(contentsOf: url)
        {
            return image
        }
        return fallback ?? bananaGlyph()
    }

    private static func bananaGlyph() -> NSImage {
        let size = NSSize(width: iconSize, height: iconSize)
        return NSImage(size: size, flipped: false) { rect in
            let attributes: [NSAttributedString.Key: Any] = [
                .font: NSFont.systemFont(ofSize: 14),
            ]
            let text = "🍌" as NSString
            let textSize = text.size(withAttributes: attributes)
            text.draw(
                at: NSPoint(
                    x: ((rect.width - textSize.width) / 2).rounded(.down),
                    y: ((rect.height - textSize.height) / 2).rounded(.down)
                ),
                withAttributes: attributes
            )
            return true
        }
    }
}

private final class PeelPaletteRowView: NSTableRowView {
    override var isEmphasized: Bool {
        get { true }
        set {}
    }

    override func drawBackground(in dirtyRect: NSRect) {
        PeelPaletteStyle.rowFill.setFill()
        bounds.fill()
    }

    override func drawSelection(in dirtyRect: NSRect) {
        PeelPaletteStyle.actionFill.setFill()
        bounds.fill()
    }

    override func drawSeparator(in dirtyRect: NSRect) {}
}

private final class PeelPaletteTileView: NSTableCellView {
    static let reuseID = NSUserInterfaceItemIdentifier("PeelPaletteTile")

    private let iconView = NSImageView()
    private let titleLabel = ClassicMenuLabel()

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        identifier = Self.reuseID
        wantsLayer = false
        iconView.imageScaling = .scaleProportionallyUpOrDown
        iconView.translatesAutoresizingMaskIntoConstraints = false
        titleLabel.font = PeelPaletteController.titleFont
        titleLabel.usesCrispText = false
        titleLabel.letterSpacing = 0
        titleLabel.lineBreakMode = .byClipping
        addSubview(iconView)
        addSubview(titleLabel)
        imageView = iconView
        let inset = PeelPaletteController.edgeInset
        NSLayoutConstraint.activate([
            iconView.leadingAnchor.constraint(equalTo: leadingAnchor, constant: inset),
            iconView.centerYAnchor.constraint(equalTo: centerYAnchor),
            iconView.widthAnchor.constraint(equalToConstant: PeelPaletteController.iconSize),
            iconView.heightAnchor.constraint(equalToConstant: PeelPaletteController.iconSize),
            titleLabel.leadingAnchor.constraint(equalTo: iconView.trailingAnchor, constant: PeelPaletteController.iconGap),
            titleLabel.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -inset),
            titleLabel.centerYAnchor.constraint(equalTo: centerYAnchor),
            titleLabel.heightAnchor.constraint(equalToConstant: 16),
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    private var drawsRule = true

    func configure(
        row: PeelPaletteController.Row,
        appearance: Appearance,
        selected: Bool,
        drawsRule: Bool
    ) {
        iconView.image = row.icon
        titleLabel.stringValue = row.title
        self.drawsRule = drawsRule
        applySelection(selected: selected, appearance: appearance)
        needsDisplay = true
    }

    func applySelection(selected: Bool, appearance: Appearance) {
        titleLabel.font = PeelPaletteController.titleFont
        titleLabel.usesCrispText = false
        titleLabel.textColor = selected ? .white : ClassicColors.standard.bodyText
    }

    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)
        guard drawsRule else { return }
        PeelPaletteStyle.rule.setFill()
        NSRect(x: 0, y: 0, width: bounds.width, height: 1).fill()
    }
}
