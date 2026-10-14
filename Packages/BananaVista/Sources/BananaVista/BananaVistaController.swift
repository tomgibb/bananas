import AppKit
import AppPlugins
import ChatCore
import ClassicUI
import Foundation

public final class BananaVistaController: NSViewController, PluginContentControlling, VistaStageViewDelegate {
    static let defaultContentSize = NSSize(width: 920, height: 640)
    static let minContentSize = NSSize(width: 760, height: 520)

    private var appearance: Appearance
    private let defaults: PluginDefaults
    private var document: VistaDocument

    private let chassis = NSView()
    private let shelf = NSView()
    private let leftRail = NSView()
    private let stageHost = NSView()
    private let stage = VistaStageView()
    private var stageW: NSLayoutConstraint?
    private var stageH: NSLayoutConstraint?

    private var floorLabel: NSTextField?
    private var materialButtons: [VistaMaterialKind: VistaMetalButton] = [:]
    private var formatButtons: [VistaArtboardFormat: VistaMetalButton] = [:]
    private var swatchButtons: [NSButton] = []
    private var turnBall: VistaTrackball?
    private var lookBall: VistaTrackball?
    private var sunBall: VistaTrackball?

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
    }

    private func build() {
        view.wantsLayer = true
        view.layer?.backgroundColor = VistaChrome.chassis.cgColor

        chassis.translatesAutoresizingMaskIntoConstraints = false
        chassis.wantsLayer = true
        chassis.layer?.backgroundColor = VistaChrome.chassis.cgColor
        view.addSubview(chassis)

        shelf.translatesAutoresizingMaskIntoConstraints = false
        shelf.wantsLayer = true
        shelf.layer?.backgroundColor = VistaChrome.ledge.cgColor
        chassis.addSubview(shelf)

        leftRail.translatesAutoresizingMaskIntoConstraints = false
        leftRail.wantsLayer = true
        leftRail.layer?.backgroundColor = VistaChrome.well.cgColor
        chassis.addSubview(leftRail)

        stageHost.translatesAutoresizingMaskIntoConstraints = false
        stageHost.wantsLayer = true
        stageHost.layer?.backgroundColor = VistaChrome.chassis.cgColor
        chassis.addSubview(stageHost)

        stage.translatesAutoresizingMaskIntoConstraints = false
        stage.delegate = self
        stageHost.addSubview(stage)

        let w = stage.widthAnchor.constraint(equalToConstant: 640)
        let h = stage.heightAnchor.constraint(equalToConstant: 360)
        stageW = w
        stageH = h

        NSLayoutConstraint.activate([
            chassis.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            chassis.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            chassis.topAnchor.constraint(equalTo: view.topAnchor),
            chassis.bottomAnchor.constraint(equalTo: view.bottomAnchor),

            shelf.leadingAnchor.constraint(equalTo: chassis.leadingAnchor),
            shelf.trailingAnchor.constraint(equalTo: chassis.trailingAnchor),
            shelf.topAnchor.constraint(equalTo: chassis.topAnchor),
            shelf.heightAnchor.constraint(equalToConstant: 52),

            leftRail.leadingAnchor.constraint(equalTo: chassis.leadingAnchor),
            leftRail.topAnchor.constraint(equalTo: shelf.bottomAnchor),
            leftRail.bottomAnchor.constraint(equalTo: chassis.bottomAnchor),
            leftRail.widthAnchor.constraint(equalToConstant: 120),

            stageHost.leadingAnchor.constraint(equalTo: leftRail.trailingAnchor),
            stageHost.trailingAnchor.constraint(equalTo: chassis.trailingAnchor),
            stageHost.topAnchor.constraint(equalTo: shelf.bottomAnchor),
            stageHost.bottomAnchor.constraint(equalTo: chassis.bottomAnchor),

            stage.centerXAnchor.constraint(equalTo: stageHost.centerXAnchor),
            stage.centerYAnchor.constraint(equalTo: stageHost.centerYAnchor),
            w, h,
        ])

        buildShelf()
        buildLeftRail()
    }

    private func buildShelf() {
        let stack = NSStackView()
        stack.orientation = .horizontal
        stack.spacing = 6
        stack.alignment = .centerY
        stack.translatesAutoresizingMaskIntoConstraints = false
        shelf.addSubview(stack)

        stack.addArrangedSubview(caption("Create", light: true))

        for kind in VistaPrimitiveKind.allCases {
            let b = VistaMetalButton()
            b.title = kind.shortLabel
            b.toolTip = kind.rawValue.capitalized
            b.tag = VistaPrimitiveKind.allCases.firstIndex(of: kind) ?? 0
            b.target = self
            b.action = #selector(addShape(_:))
            stack.addArrangedSubview(b)
            b.widthAnchor.constraint(equalToConstant: 40).isActive = true
            b.heightAnchor.constraint(equalToConstant: 28).isActive = true
        }

        let spacer = NSView()
        spacer.setContentHuggingPriority(.defaultLow, for: .horizontal)
        stack.addArrangedSubview(spacer)

        let floorBtn = VistaMetalButton()
        floorBtn.title = "Floor"
        floorBtn.target = self
        floorBtn.action = #selector(cycleFloor)
        stack.addArrangedSubview(floorBtn)
        floorBtn.widthAnchor.constraint(equalToConstant: 48).isActive = true
        floorBtn.heightAnchor.constraint(equalToConstant: 28).isActive = true

        let floorName = caption("Pool", light: true)
        floorLabel = floorName
        stack.addArrangedSubview(floorName)

        for format in [VistaArtboardFormat.widescreen, .square] {
            let b = VistaMetalButton()
            b.title = format.title
            b.tag = format == .widescreen ? 0 : 1
            b.target = self
            b.action = #selector(formatClicked(_:))
            formatButtons[format] = b
            stack.addArrangedSubview(b)
            b.widthAnchor.constraint(equalToConstant: 44).isActive = true
            b.heightAnchor.constraint(equalToConstant: 28).isActive = true
        }

        let toss = VistaMetalButton()
        toss.title = "Toss"
        toss.target = self
        toss.action = #selector(tossSelected)
        stack.addArrangedSubview(toss)
        toss.widthAnchor.constraint(equalToConstant: 44).isActive = true
        toss.heightAnchor.constraint(equalToConstant: 28).isActive = true

        let save = VistaMetalButton()
        save.title = "Save"
        save.target = self
        save.action = #selector(savePNG)
        stack.addArrangedSubview(save)
        save.widthAnchor.constraint(equalToConstant: 48).isActive = true
        save.heightAnchor.constraint(equalToConstant: 28).isActive = true

        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: shelf.leadingAnchor, constant: 10),
            stack.trailingAnchor.constraint(equalTo: shelf.trailingAnchor, constant: -10),
            stack.centerYAnchor.constraint(equalTo: shelf.centerYAnchor),
        ])
    }

    private func buildLeftRail() {
        let stack = NSStackView()
        stack.orientation = .vertical
        stack.spacing = 10
        stack.alignment = .centerX
        stack.translatesAutoresizingMaskIntoConstraints = false
        leftRail.addSubview(stack)

        stack.addArrangedSubview(caption("Look", light: false))
        let look = VistaTrackball()
        look.caption = "Look"
        look.onChange = { [weak self] dx, dy in
            self?.stage.nudgeLook(dx: dx, dy: dy)
        }
        lookBall = look
        stack.addArrangedSubview(look)
        look.widthAnchor.constraint(equalToConstant: 72).isActive = true
        look.heightAnchor.constraint(equalToConstant: 88).isActive = true

        stack.addArrangedSubview(caption("Turn", light: false))
        let turn = VistaTrackball()
        turn.caption = "Turn"
        turn.onChange = { [weak self] dx, dy in
            self?.nudgeTurn(dx: dx, dy: dy)
        }
        turnBall = turn
        stack.addArrangedSubview(turn)
        turn.widthAnchor.constraint(equalToConstant: 72).isActive = true
        turn.heightAnchor.constraint(equalToConstant: 88).isActive = true

        stack.addArrangedSubview(caption("Sun", light: false))
        let sun = VistaTrackball()
        sun.caption = "Sun"
        sun.onChange = { [weak self] dx, dy in
            self?.nudgeSun(dx: dx, dy: dy)
        }
        sunBall = sun
        stack.addArrangedSubview(sun)
        sun.widthAnchor.constraint(equalToConstant: 72).isActive = true
        sun.heightAnchor.constraint(equalToConstant: 88).isActive = true

        stack.addArrangedSubview(caption("Shader", light: false))
        for kind in VistaMaterialKind.allCases {
            let b = VistaMetalButton()
            b.title = kind.title
            b.tag = VistaMaterialKind.allCases.firstIndex(of: kind) ?? 0
            b.target = self
            b.action = #selector(materialClicked(_:))
            materialButtons[kind] = b
            stack.addArrangedSubview(b)
            b.widthAnchor.constraint(equalToConstant: 88).isActive = true
            b.heightAnchor.constraint(equalToConstant: 24).isActive = true
        }

        stack.addArrangedSubview(caption("Color", light: false))
        let swatches = NSStackView()
        swatches.orientation = .vertical
        swatches.spacing = 4
        swatches.alignment = .centerX
        for row in 0..<2 {
            let rowStack = NSStackView()
            rowStack.orientation = .horizontal
            rowStack.spacing = 4
            for col in 0..<4 {
                let index = row * 4 + col
                let b = NSButton(frame: .zero)
                b.isBordered = false
                b.wantsLayer = true
                b.layer?.cornerRadius = 3
                b.layer?.backgroundColor = VistaPalette.nsColor(at: index).cgColor
                b.tag = index
                b.target = self
                b.action = #selector(swatchClicked(_:))
                swatchButtons.append(b)
                rowStack.addArrangedSubview(b)
                b.widthAnchor.constraint(equalToConstant: 18).isActive = true
                b.heightAnchor.constraint(equalToConstant: 18).isActive = true
            }
            swatches.addArrangedSubview(rowStack)
        }
        stack.addArrangedSubview(swatches)

        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: leftRail.topAnchor, constant: 10),
            stack.centerXAnchor.constraint(equalTo: leftRail.centerXAnchor),
        ])
    }

    private func caption(_ text: String, light: Bool) -> NSTextField {
        let label = NSTextField(labelWithString: text)
        label.font = .systemFont(ofSize: 10, weight: .semibold)
        label.textColor = light ? VistaChrome.lightLabel : VistaChrome.label
        return label
    }

    // MARK: Actions

    @objc private func addShape(_ sender: NSButton) {
        let kinds = VistaPrimitiveKind.allCases
        guard sender.tag >= 0, sender.tag < kinds.count else { return }
        document.add(kinds[sender.tag])
        persistAndRefresh()
    }

    @objc private func cycleFloor() {
        document.cycleFloor()
        persistAndRefresh()
    }

    @objc private func formatClicked(_ sender: NSButton) {
        document.format = sender.tag == 0 ? .widescreen : .square
        persistAndRefresh()
    }

    @objc private func tossSelected() {
        document.removeSelected()
        persistAndRefresh()
    }

    @objc private func materialClicked(_ sender: NSButton) {
        let kinds = VistaMaterialKind.allCases
        guard sender.tag >= 0, sender.tag < kinds.count else { return }
        let kind = kinds[sender.tag]
        document.updateSelected { $0.material = kind }
        persistAndRefresh()
    }

    @objc private func swatchClicked(_ sender: NSButton) {
        let index = sender.tag
        document.updateSelected { $0.colorIndex = index }
        persistAndRefresh()
    }

    private func nudgeTurn(dx: CGFloat, dy: CGFloat) {
        document.updateSelected { object in
            object.rotationDegrees.y += Float(dx) * 0.8
            object.rotationDegrees.x += Float(dy) * 0.8
        }
        persistAndRefresh()
    }

    private func nudgeSun(dx: CGFloat, dy: CGFloat) {
        document.sunYaw += Float(dx) * 0.015
        document.sunPitch = max(0.2, min(1.4, document.sunPitch + Float(dy) * 0.015))
        persistAndRefresh()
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
        refreshChrome()
    }

    // MARK: Refresh

    private func persistAndRefresh() {
        VistaDocumentStore.save(document, to: defaults)
        refresh()
    }

    private func refresh() {
        stage.apply(document: document)
        updateStageAspect()
        refreshChrome()
    }

    private func refreshChrome() {
        floorLabel?.stringValue = document.floor.title
        for (format, button) in formatButtons {
            button.isChosen = format == document.format
        }
        let selectedMaterial = document.selected?.material
        for (kind, button) in materialButtons {
            button.isChosen = kind == selectedMaterial
            button.isEnabled = document.selectedID != nil
        }
        for button in swatchButtons {
            button.isEnabled = document.selectedID != nil
            let chosen = document.selected?.colorIndex == button.tag
            button.layer?.borderWidth = chosen ? 2 : 0
            button.layer?.borderColor = VistaChrome.accent.cgColor
        }
    }

    private func updateStageAspect() {
        let host = stageHost.bounds.size
        let available = NSSize(width: max(40, host.width - 28), height: max(40, host.height - 28))
        let aspect = document.format.aspectWidthOverHeight
        var width = available.width
        var height = width / aspect
        if height > available.height {
            height = available.height
            width = height * aspect
        }
        stageW?.constant = width
        stageH?.constant = height
    }

    public override func viewDidLayout() {
        super.viewDidLayout()
        updateStageAspect()
    }
}
