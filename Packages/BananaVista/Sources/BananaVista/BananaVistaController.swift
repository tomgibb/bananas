import AppKit
import AppPlugins
import ChatCore
import ClassicUI
import Foundation

public final class BananaVistaController: NSViewController, PluginContentControlling, VistaStageViewDelegate {
    static let defaultContentSize = NSSize(width: 960, height: 680)
    static let minContentSize = NSSize(width: 800, height: 560)

    private var appearance: Appearance
    private let defaults: PluginDefaults
    private var document: VistaDocument

    private let stage = VistaStageView()
    private let stageHost = NSView()

    private var floorPopup: ClassicPopupButton?
    private var skyPopup: ClassicPopupButton?
    private var formatPopup: ClassicPopupButton?
    private var materialPopup: ClassicPopupButton?
    private var sizeSlider: ClassicSlider?
    private var sizeLabel: ClassicLabel?
    private var clutView: VistaCLUTView?
    private var previewView: NSImageView?
    private var vibeAButton: NSButton?
    private var vibeBButton: NSButton?
    private var updatingControls = false

    public init(appearance: Appearance, defaults: PluginDefaults) {
        self.appearance = appearance
        self.defaults = defaults
        self.document = VistaDocumentStore.load(from: defaults)
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    public override func loadView() {
        view = NSView(frame: NSRect(origin: .zero, size: Self.defaultContentSize))
    }

    public override func viewDidLoad() {
        super.viewDidLoad()
        build()
        refresh()
    }

    public func applyAppearance(_ appearance: Appearance) {
        self.appearance = appearance
        view.subviews.forEach { $0.removeFromSuperview() }
        build()
        refresh()
    }

    private func build() {
        ClassicLayout.paintWindowBackground(view)

        let shelf = makeShelf()
        let left = makeLeftRail()

        stageHost.translatesAutoresizingMaskIntoConstraints = false
        stageHost.wantsLayer = true
        stageHost.layer?.backgroundColor = ClassicColors.standard.windowBackground.cgColor
        view.addSubview(stageHost)

        stage.translatesAutoresizingMaskIntoConstraints = false
        stage.delegate = self
        stageHost.addSubview(stage)

        NSLayoutConstraint.activate([
            shelf.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            shelf.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            shelf.topAnchor.constraint(equalTo: view.topAnchor),
            shelf.heightAnchor.constraint(equalToConstant: 40),

            left.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            left.topAnchor.constraint(equalTo: shelf.bottomAnchor),
            left.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            left.widthAnchor.constraint(equalToConstant: 196),

            stageHost.leadingAnchor.constraint(equalTo: left.trailingAnchor),
            stageHost.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            stageHost.topAnchor.constraint(equalTo: shelf.bottomAnchor),
            stageHost.bottomAnchor.constraint(equalTo: view.bottomAnchor),

            stage.leadingAnchor.constraint(equalTo: stageHost.leadingAnchor),
            stage.trailingAnchor.constraint(equalTo: stageHost.trailingAnchor),
            stage.topAnchor.constraint(equalTo: stageHost.topAnchor),
            stage.bottomAnchor.constraint(equalTo: stageHost.bottomAnchor),
        ])
    }

    private func makeShelf() -> NSView {
        let bar = NSView()
        bar.translatesAutoresizingMaskIntoConstraints = false
        bar.wantsLayer = true
        bar.layer?.backgroundColor = ClassicColors.standard.windowBackground.cgColor
        view.addSubview(bar)

        let stack = NSStackView()
        stack.orientation = .horizontal
        stack.spacing = 6
        stack.alignment = .centerY
        stack.translatesAutoresizingMaskIntoConstraints = false
        bar.addSubview(stack)

        stack.addArrangedSubview(ClassicLayout.label("Create"))

        for kind in VistaPrimitiveKind.allCases {
            let button = VistaShapeButton()
            button.kind = kind
            button.toolTip = kind.rawValue.capitalized
            button.tag = VistaPrimitiveKind.allCases.firstIndex(of: kind) ?? 0
            button.target = self
            button.action = #selector(addShape(_:))
            stack.addArrangedSubview(button)
        }

        let spacer = NSView()
        spacer.setContentHuggingPriority(.defaultLow, for: .horizontal)
        stack.addArrangedSubview(spacer)

        let floor = ClassicPopupButton()
        floor.isCompact = true
        floor.items = VistaFloorKind.allCases.enumerated().map {
            ClassicPopupItem(title: $0.element.title, tag: $0.offset)
        }
        floor.target = self
        floor.action = #selector(floorChanged(_:))
        floorPopup = floor
        stack.addArrangedSubview(floor)
        floor.widthAnchor.constraint(equalToConstant: 88).isActive = true

        let sky = ClassicPopupButton()
        sky.isCompact = true
        sky.items = VistaSkyKind.allCases.enumerated().map {
            ClassicPopupItem(title: $0.element.title, tag: $0.offset)
        }
        sky.target = self
        sky.action = #selector(skyChanged(_:))
        skyPopup = sky
        stack.addArrangedSubview(sky)
        sky.widthAnchor.constraint(equalToConstant: 88).isActive = true

        let roll = ClassicButton(title: "Roll")
        roll.toolTip = "Shuffle floor, sky, colors recipe, and sun — new postcard vibe"
        roll.target = self
        roll.action = #selector(rollEverything)
        stack.addArrangedSubview(roll)

        let format = ClassicPopupButton()
        format.isCompact = true
        format.items = [
            ClassicPopupItem(title: VistaArtboardFormat.widescreen.title, tag: 0),
            ClassicPopupItem(title: VistaArtboardFormat.square.title, tag: 1),
        ]
        format.target = self
        format.action = #selector(formatChanged(_:))
        formatPopup = format
        stack.addArrangedSubview(format)
        format.widthAnchor.constraint(equalToConstant: 64).isActive = true

        let toss = ClassicButton(title: "Toss")
        toss.target = self
        toss.action = #selector(tossSelected)
        stack.addArrangedSubview(toss)

        let save = ClassicButton(title: "Save")
        save.target = self
        save.action = #selector(savePNG)
        stack.addArrangedSubview(save)

        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: bar.leadingAnchor, constant: 8),
            stack.trailingAnchor.constraint(equalTo: bar.trailingAnchor, constant: -8),
            stack.centerYAnchor.constraint(equalTo: bar.centerYAnchor),
        ])
        return bar
    }

    private func makeLeftRail() -> NSView {
        let rail = NSView()
        rail.translatesAutoresizingMaskIntoConstraints = false
        rail.wantsLayer = true
        rail.layer?.backgroundColor = ClassicColors.standard.windowBackground.cgColor
        view.addSubview(rail)

        let stack = NSStackView()
        stack.orientation = .vertical
        stack.alignment = .centerX
        stack.spacing = 6
        stack.translatesAutoresizingMaskIntoConstraints = false
        rail.addSubview(stack)

        // Live thumb (Bryce preview well) + shape shelf (Bryce nano-create)
        let preview = NSImageView()
        preview.imageScaling = .scaleProportionallyUpOrDown
        preview.wantsLayer = true
        preview.layer?.backgroundColor = NSColor.black.cgColor
        preview.layer?.borderWidth = 1
        preview.layer?.borderColor = ClassicColors.standard.windowBorder.cgColor
        preview.toolTip = "Live stage preview"
        previewView = preview
        stack.addArrangedSubview(preview)
        preview.widthAnchor.constraint(equalToConstant: 168).isActive = true
        preview.heightAnchor.constraint(equalToConstant: 72).isActive = true

        let nano = NSGridView()
        nano.rowSpacing = 2
        nano.columnSpacing = 2
        nano.xPlacement = .fill
        nano.yPlacement = .fill
        let kinds = VistaPrimitiveKind.allCases
        var row: [NSView] = []
        for (i, kind) in kinds.enumerated() {
            let button = VistaShapeButton()
            button.kind = kind
            button.toolTip = kind.rawValue.capitalized
            button.tag = i
            button.target = self
            button.action = #selector(addShape(_:))
            row.append(button)
            if row.count == 4 || i == kinds.count - 1 {
                while row.count < 4 {
                    let pad = NSView()
                    pad.setContentHuggingPriority(.defaultLow, for: .horizontal)
                    row.append(pad)
                }
                nano.addRow(with: row)
                row = []
            }
        }
        stack.addArrangedSubview(nano)
        nano.widthAnchor.constraint(equalToConstant: 168).isActive = true

        let padXZ = VistaArrowPad()
        padXZ.artName = "padXZ"
        padXZ.caption = "Move"
        padXZ.toolTip = "Move selection on the ground — or the floor if nothing is selected"
        padXZ.onNudge = { [weak self] dx, dy in
            // AppKit Y-up: pad up should move forward (−Z).
            self?.nudgeTranslate(dx: dx, dz: -dy, live: true)
        }
        padXZ.onEnd = { [weak self] in self?.commitLiveEdits() }
        stack.addArrangedSubview(padXZ)

        let padY = VistaArrowPad()
        padY.artName = "padY"
        padY.caption = "Height"
        padY.toolTip = "Raise / lower selection"
        padY.onNudge = { [weak self] _, dy in
            self?.nudgeHeight(dy: dy, live: true)
        }
        padY.onEnd = { [weak self] in self?.commitLiveEdits() }
        stack.addArrangedSubview(padY)

        let padRot = VistaArrowPad()
        padRot.artName = "padRotate"
        padRot.caption = "Spin"
        padRot.toolTip = "Yaw selection — or spin the floor if nothing is selected"
        padRot.onNudge = { [weak self] dx, _ in
            self?.nudgeSpin(dx: dx, live: true)
        }
        padRot.onEnd = { [weak self] in self?.commitLiveEdits() }
        stack.addArrangedSubview(padRot)

        let look = VistaTrackball()
        look.role = .look
        look.onChange = { [weak self] dx, dy in
            self?.stage.nudgeLook(dx: dx, dy: dy)
        }
        stack.addArrangedSubview(look)
        look.widthAnchor.constraint(equalToConstant: 120).isActive = true
        look.heightAnchor.constraint(equalToConstant: 134).isActive = true

        let spheres = NSStackView()
        spheres.orientation = .horizontal
        spheres.spacing = 4
        spheres.alignment = .centerY

        func sphere(art: String, caption: String, drag: @escaping (CGFloat, CGFloat) -> Void) -> VistaArtHit {
            let hit = VistaArtHit(
                size: NSSize(width: 32, height: 32),
                art: art,
                fallback: "sphere",
                caption: ""
            )
            hit.toolTip = caption
            hit.onDrag = drag
            hit.onEnd = { [weak self] in self?.commitLiveEdits() }
            return hit
        }

        spheres.addArrangedSubview(sphere(art: "sphereTurn", caption: "Turn") { [weak self] dx, dy in
            self?.nudgeTurn(dx: dx, dy: dy, live: true)
        })
        spheres.addArrangedSubview(sphere(art: "sphereSun", caption: "Sun") { [weak self] dx, dy in
            self?.nudgeSun(dx: dx, dy: dy, live: true)
        })
        spheres.addArrangedSubview(sphere(art: "sphereSize", caption: "Size") { [weak self] dx, _ in
            self?.nudgeSize(dx: dx, live: true)
        })
        spheres.addArrangedSubview(sphere(art: "sphereFloor", caption: "Floor spin") { [weak self] dx, _ in
            self?.nudgeFloorYaw(dx: dx, live: true)
        })
        spheres.addArrangedSubview(sphere(art: "sphereZoom", caption: "Zoom") { [weak self] _, dy in
            self?.stage.nudgeOrbitDistance(Float(dy) * -0.05)
        })
        stack.addArrangedSubview(spheres)

        let material = ClassicPopupButton()
        material.isCompact = true
        material.items = VistaMaterialKind.allCases.enumerated().map {
            ClassicPopupItem(title: $0.element.title, tag: $0.offset)
        }
        material.target = self
        material.action = #selector(materialChanged(_:))
        materialPopup = material
        stack.addArrangedSubview(material)
        material.widthAnchor.constraint(equalToConstant: 120).isActive = true

        let sizeRow = NSStackView()
        sizeRow.orientation = .horizontal
        sizeRow.spacing = 6
        sizeRow.alignment = .centerY
        let slider = ClassicSlider()
        slider.minValue = 0.2
        slider.maxValue = 3
        slider.doubleValue = 1
        slider.target = self
        slider.action = #selector(sizeChanged(_:))
        sizeSlider = slider
        let value = ClassicLabel("1.0")
        sizeLabel = value
        sizeRow.addArrangedSubview(slider)
        sizeRow.addArrangedSubview(value)
        stack.addArrangedSubview(sizeRow)
        slider.widthAnchor.constraint(equalToConstant: 120).isActive = true
        value.widthAnchor.constraint(equalToConstant: 28).isActive = true

        let vibeRow = NSStackView()
        vibeRow.orientation = .horizontal
        vibeRow.spacing = 6
        vibeRow.alignment = .centerY
        let vibeLabel = ClassicLayout.label("Vibe")
        vibeRow.addArrangedSubview(vibeLabel)
        let aBtn = NSButton(title: "A", target: self, action: #selector(pickVibeA))
        aBtn.bezelStyle = .smallSquare
        aBtn.toolTip = "CLUT paints sky/floor color A (when nothing selected)"
        vibeAButton = aBtn
        let bBtn = NSButton(title: "B", target: self, action: #selector(pickVibeB))
        bBtn.bezelStyle = .smallSquare
        bBtn.toolTip = "CLUT paints sky/floor color B (when nothing selected)"
        vibeBButton = bBtn
        vibeRow.addArrangedSubview(aBtn)
        vibeRow.addArrangedSubview(bBtn)
        aBtn.widthAnchor.constraint(equalToConstant: 28).isActive = true
        aBtn.heightAnchor.constraint(equalToConstant: 22).isActive = true
        bBtn.widthAnchor.constraint(equalToConstant: 28).isActive = true
        bBtn.heightAnchor.constraint(equalToConstant: 22).isActive = true
        stack.addArrangedSubview(vibeRow)

        let clut = VistaCLUTView()
        clut.onPick = { [weak self] index in
            self?.paintColor(index)
        }
        clut.toolTip = "With a shape selected: paint it. With nothing selected: seed vibe A/B for sky + floor."
        clutView = clut
        stack.addArrangedSubview(clut)
        clut.widthAnchor.constraint(equalToConstant: min(168, clut.intrinsicContentSize.width)).isActive = true
        clut.heightAnchor.constraint(equalToConstant: clut.intrinsicContentSize.height).isActive = true

        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: rail.leadingAnchor, constant: 8),
            stack.trailingAnchor.constraint(equalTo: rail.trailingAnchor, constant: -8),
            stack.topAnchor.constraint(equalTo: rail.topAnchor, constant: 8),
            stack.bottomAnchor.constraint(lessThanOrEqualTo: rail.bottomAnchor, constant: -8),
        ])
        return rail
    }

    // MARK: - Actions

    @objc private func addShape(_ sender: NSButton) {
        let kinds = VistaPrimitiveKind.allCases
        guard sender.tag >= 0, sender.tag < kinds.count else { return }
        document.add(kinds[sender.tag])
        persistAndRefresh()
    }

    @objc private func floorChanged(_ sender: ClassicPopupButton) {
        let kinds = VistaFloorKind.allCases
        guard sender.selectedTag >= 0, sender.selectedTag < kinds.count else { return }
        document.floor = kinds[sender.selectedTag]
        persistAndRefresh()
    }

    @objc private func skyChanged(_ sender: ClassicPopupButton) {
        let kinds = VistaSkyKind.allCases
        guard sender.selectedTag >= 0, sender.selectedTag < kinds.count else { return }
        document.sky = kinds[sender.selectedTag]
        persistAndRefresh()
    }

    @objc private func rollEverything() {
        document.rollEverything()
        persistAndRefresh()
    }

    @objc private func formatChanged(_ sender: ClassicPopupButton) {
        document.format = sender.selectedTag == 0 ? .widescreen : .square
        persistAndRefresh()
    }

    @objc private func materialChanged(_ sender: ClassicPopupButton) {
        let kinds = VistaMaterialKind.allCases
        guard sender.selectedTag >= 0, sender.selectedTag < kinds.count else { return }
        document.updateSelected { $0.material = kinds[sender.selectedTag] }
        persistAndRefresh()
    }

    @objc private func sizeChanged(_ sender: ClassicSlider) {
        guard !updatingControls else { return }
        document.updateSelected { $0.scale = Float(sender.doubleValue) }
        sizeLabel?.stringValue = String(format: "%.1f", sender.doubleValue)
        persistAndRefresh()
    }

    private func paintColor(_ index: Int) {
        if document.selectedID != nil {
            document.updateSelected { $0.colorIndex = index }
        } else {
            document.paintVibe(index)
        }
        persistAndRefresh()
    }

    @objc private func pickVibeA() {
        document.vibeSlot = .a
        document.selectedID = nil
        persistAndRefresh()
    }

    @objc private func pickVibeB() {
        document.vibeSlot = .b
        document.selectedID = nil
        persistAndRefresh()
    }

    @objc private func tossSelected() {
        document.removeSelected()
        persistAndRefresh()
    }

    private func nudgeTurn(dx: CGFloat, dy: CGFloat, live: Bool = false) {
        if document.selectedID == nil {
            document.nudgeFloor(dx: 0, dz: 0, dyaw: Float(dx) * 0.012)
            pushFloorLive()
        } else {
            document.updateSelected { object in
                object.rotationDegrees.y += Float(dx) * 0.55
                object.rotationDegrees.x += Float(dy) * 0.55
            }
            pushSelectedLive()
        }
        if !live { commitLiveEdits() }
    }

    private func nudgeSun(dx: CGFloat, dy: CGFloat, live: Bool = false) {
        document.sunYaw += Float(dx) * 0.012
        document.sunPitch = max(0.2, min(1.4, document.sunPitch + Float(dy) * 0.012))
        stage.apply(document: document)
        if !live { commitLiveEdits() }
    }

    private func nudgeTranslate(dx: CGFloat, dz: CGFloat, live: Bool = false) {
        // Click steps (±1) get a fixed stride; drag deltas are already small.
        let stride: Float = (abs(dx) == 1 && abs(dz) == 0) || (abs(dz) == 1 && abs(dx) == 0) ? 0.45 : 1.0
        if document.selectedID == nil {
            document.nudgeFloor(dx: Float(dx) * 0.55 * stride, dz: Float(dz) * 0.55 * stride)
            pushFloorLive()
        } else {
            document.updateSelected { object in
                object.position.x += Float(dx) * 0.2 * stride
                object.position.z += Float(dz) * 0.2 * stride
            }
            pushSelectedLive()
        }
        if !live { commitLiveEdits() }
    }

    private func nudgeHeight(dy: CGFloat, live: Bool = false) {
        let stride: Float = abs(dy) == 1 ? 0.35 : 1.0
        document.updateSelected { object in
            object.position.y = max(0.05, object.position.y + Float(dy) * 0.12 * stride)
        }
        pushSelectedLive()
        if !live { commitLiveEdits() }
    }

    private func nudgeSpin(dx: CGFloat, live: Bool = false) {
        let stride: Float = abs(dx) == 1 ? 8 : 1
        if document.selectedID == nil {
            document.nudgeFloor(dx: 0, dz: 0, dyaw: Float(dx) * 0.035 * stride)
            pushFloorLive()
        } else {
            document.updateSelected { object in
                object.rotationDegrees.y += Float(dx) * 1.4 * stride
            }
            pushSelectedLive()
        }
        if !live { commitLiveEdits() }
    }

    private func nudgeSize(dx: CGFloat, live: Bool = false) {
        document.updateSelected { object in
            object.scale = max(0.2, min(3, object.scale + Float(dx) * 0.012))
        }
        pushSelectedLive()
        refreshControls()
        if !live { commitLiveEdits() }
    }

    private func nudgeFloorYaw(dx: CGFloat, live: Bool = false) {
        document.nudgeFloor(dx: 0, dz: 0, dyaw: Float(dx) * 0.015)
        pushFloorLive()
        if !live { commitLiveEdits() }
    }

    private func pushFloorLive() {
        stage.applyFloorLive(
            offsetX: document.floorOffsetX,
            offsetZ: document.floorOffsetZ,
            yaw: document.floorYaw
        )
    }

    private func pushSelectedLive() {
        guard let selected = document.selected else { return }
        stage.applyObjectLive(selected)
    }

    private func commitLiveEdits() {
        VistaDocumentStore.save(document, to: defaults)
        if let thumb = stage.snapshotImage(size: NSSize(width: 168, height: 72)) {
            previewView?.image = thumb
        }
        refreshControls()
    }

    func stageDidUpdateFloor(offsetX: Float, offsetZ: Float, yaw: Float) {
        document.floorOffsetX = offsetX
        document.floorOffsetZ = offsetZ
        document.floorYaw = yaw
        VistaDocumentStore.save(document, to: defaults)
    }

    @objc private func savePNG() {
        let aspect = document.format.aspectWidthOverHeight
        let width: CGFloat = document.format == .square ? 1080 : 1920
        let height = width / aspect
        guard let image = stage.snapshotImage(size: NSSize(width: width, height: height)) else { return }

        let panel = NSSavePanel()
        panel.allowedContentTypes = [.png]
        panel.nameFieldStringValue = "BananaVista.png"
        let present: (NSApplication.ModalResponse) -> Void = { response in
            guard response == .OK, let url = panel.url else { return }
            guard let tiff = image.tiffRepresentation,
                  let rep = NSBitmapImageRep(data: tiff),
                  let png = rep.representation(using: .png, properties: [:])
            else { return }
            try? png.write(to: url)
        }
        if let window = view.window {
            panel.beginSheetModal(for: window, completionHandler: present)
        } else {
            panel.begin(completionHandler: present)
        }
    }

    func stageDidSelect(id: UUID?) {
        document.select(id)
        persistAndRefresh()
    }

    func stageDidUpdate(_ object: VistaObject) {
        document.replace(object)
        VistaDocumentStore.save(document, to: defaults)
        refreshControls()
    }

    // MARK: - Refresh

    private func persistAndRefresh() {
        VistaDocumentStore.save(document, to: defaults)
        refresh()
    }

    private func refresh() {
        stage.apply(document: document)
        refreshControls()
        if let thumb = stage.snapshotImage(size: NSSize(width: 168, height: 72)) {
            previewView?.image = thumb
        }
    }

    private func refreshControls() {
        updatingControls = true
        defer { updatingControls = false }

        if let idx = VistaFloorKind.allCases.firstIndex(of: document.floor) {
            floorPopup?.selectedTag = idx
        }
        if let idx = VistaSkyKind.allCases.firstIndex(of: document.sky) {
            skyPopup?.selectedTag = idx
        }
        formatPopup?.selectedTag = document.format == .widescreen ? 0 : 1

        let hasSelection = document.selectedID != nil
        materialPopup?.isEnabled = hasSelection
        sizeSlider?.isEnabled = hasSelection
        clutView?.isEnabled = true

        vibeAButton?.wantsLayer = true
        vibeBButton?.wantsLayer = true
        vibeAButton?.layer?.backgroundColor = VistaPalette.nsColor(at: document.colorA).cgColor
        vibeBButton?.layer?.backgroundColor = VistaPalette.nsColor(at: document.colorB).cgColor
        vibeAButton?.layer?.borderWidth = document.vibeSlot == .a && !hasSelection ? 2 : 1
        vibeBButton?.layer?.borderWidth = document.vibeSlot == .b && !hasSelection ? 2 : 1
        vibeAButton?.layer?.borderColor = ClassicColors.standard.windowBorder.cgColor
        vibeBButton?.layer?.borderColor = ClassicColors.standard.windowBorder.cgColor

        if let selected = document.selected {
            if let m = VistaMaterialKind.allCases.firstIndex(of: selected.material) {
                materialPopup?.selectedTag = m
            }
            sizeSlider?.doubleValue = Double(selected.scale)
            sizeLabel?.stringValue = String(format: "%.1f", selected.scale)
            clutView?.selectedIndex = selected.colorIndex
        } else {
            sizeLabel?.stringValue = "—"
            clutView?.selectedIndex = document.vibeSlot == .a ? document.colorA : document.colorB
        }
    }

}
