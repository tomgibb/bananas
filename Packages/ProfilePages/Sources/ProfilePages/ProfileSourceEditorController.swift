import AppKit
import AppPlugins
import ChatCore
import ClassicUI

/// Compact BananaPublic panel for background + text color overrides.
public final class ProfileSourceEditorController: NSViewController, PluginContentControlling {
    public var onSaveStyles: ((ProfileStyleOverrides) -> Void)?
    public var onClose: (() -> Void)?

    private var appearance: Appearance
    private var backgroundColorField: NSTextField?
    private var backgroundImageField: NSTextField?
    private var backgroundFitPopup: ClassicPopupButton?
    private var textColorField: NSTextField?
    private var linkColorPopup: ClassicPopupButton?
    private var statusLabel: NSTextField?
    private weak var saveButton: ClassicButton?
    private var overrides: ProfileStyleOverrides

    private static let savingTextColor = ClassicColors.rgb(0, 128, 0)

    public init(appearance: Appearance, css: String) {
        self.appearance = appearance
        self.overrides = ProfilePageCSS.overrides(from: css)
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    public override func loadView() {
        view = NSView()
        rebuild()
    }

    public func applyAppearance(_ appearance: Appearance) {
        self.appearance = appearance
        rebuild()
    }

    public func preferredContentSize() -> NSSize {
        view.layoutSubtreeIfNeeded()
        let size = view.fittingSize
        return NSSize(width: max(ceil(size.width), 300), height: max(ceil(size.height), 1))
    }

    public func setBusy(_ busy: Bool, message: String = "") {
        saveButton?.isEnabled = !busy
        statusLabel?.stringValue = message
        statusLabel?.isHidden = message.isEmpty && !busy
        if busy && message.isEmpty {
            statusLabel?.stringValue = "Saving…"
            statusLabel?.isHidden = false
            statusLabel?.textColor = Self.savingTextColor
        } else if !message.isEmpty {
            statusLabel?.textColor = ClassicColors.standard.errorText
        }
    }

    private func rebuild() {
        overrides = currentOverrides()

        view.subviews.forEach { $0.removeFromSuperview() }
        ClassicLayout.paintWindowBackground(view)

        let backgroundColor = ClassicTextField(placeholder: "#dddddd")
        backgroundColor.stringValue = overrides.backgroundColor
        backgroundColorField = backgroundColor

        let backgroundImage = ClassicTextField(placeholder: "https://…")
        backgroundImage.stringValue = overrides.backgroundImageURL
        backgroundImageField = backgroundImage

        let fitPopup = ClassicPopupButton()
        fitPopup.items = ProfileBackgroundImageFit.allCases.enumerated().map { index, fit in
            ClassicPopupItem(title: fit.title, tag: index + 1)
        }
        fitPopup.selectedTag = (ProfileBackgroundImageFit.allCases.firstIndex(of: overrides.backgroundImageFit) ?? 0) + 1
        fitPopup.target = self
        fitPopup.action = #selector(backgroundFitChanged(_:))
        backgroundFitPopup = fitPopup

        let textColor = ClassicTextField(placeholder: "#262626")
        textColor.stringValue = overrides.textColor
        textColorField = textColor

        let linkPopup = ClassicPopupButton()
        linkPopup.items = ProfileLinkColorScheme.allCases.enumerated().map { index, scheme in
            ClassicPopupItem(title: scheme.title, tag: index + 1)
        }
        linkPopup.selectedTag = (ProfileLinkColorScheme.allCases.firstIndex(of: overrides.linkColor) ?? 0) + 1
        linkPopup.target = self
        linkPopup.action = #selector(linkColorChanged(_:))
        linkColorPopup = linkPopup

        let save = ClassicButton(title: "Save")
        save.target = self
        save.action = #selector(saveStyles)
        saveButton = save
        let dismiss = ClassicButton(title: "Close")
        dismiss.target = self
        dismiss.action = #selector(closeSource)
        let buttons = ClassicLayout.buttonRow(secondary: dismiss, primary: save)

        let status = ClassicLabel("")
        status.textColor = ClassicColors.standard.errorText
        status.isHidden = true
        status.setContentHuggingPriority(.defaultHigh, for: .horizontal)
        status.setContentCompressionResistancePriority(.defaultHigh, for: .horizontal)
        statusLabel = status

        let heading = ClassicLabel("Style Overrides")
        heading.font = ClassicTypography.standard.body

        let stack = ClassicLayout.stack([
            heading,
            ClassicLayout.labeledField("Background color (hex)", backgroundColor),
            ClassicLayout.labeledField("Background image (url)", backgroundImage),
            ClassicLayout.labeledField("Background image fit", fitPopup),
            ClassicLayout.labeledField("Text color (hex)", textColor),
            ClassicLayout.labeledField("Links", linkPopup),
            buttons,
            status,
        ])
        ClassicLayout.install(stack, in: view)

        backgroundColor.widthAnchor.constraint(equalTo: stack.widthAnchor).isActive = true
        backgroundImage.widthAnchor.constraint(equalTo: stack.widthAnchor).isActive = true
        fitPopup.widthAnchor.constraint(equalTo: stack.widthAnchor).isActive = true
        textColor.widthAnchor.constraint(equalTo: stack.widthAnchor).isActive = true
        linkPopup.widthAnchor.constraint(equalTo: stack.widthAnchor).isActive = true
    }

    private func currentOverrides() -> ProfileStyleOverrides {
        ProfileStyleOverrides(
            backgroundColor: backgroundColorField?.stringValue ?? overrides.backgroundColor,
            backgroundImageURL: backgroundImageField?.stringValue ?? overrides.backgroundImageURL,
            backgroundImageFit: selectedFit(),
            textColor: textColorField?.stringValue ?? overrides.textColor,
            linkColor: selectedLinkColor()
        )
    }

    private func selectedFit() -> ProfileBackgroundImageFit {
        guard let popup = backgroundFitPopup else { return overrides.backgroundImageFit }
        let index = popup.selectedTag - 1
        guard ProfileBackgroundImageFit.allCases.indices.contains(index) else {
            return overrides.backgroundImageFit
        }
        return ProfileBackgroundImageFit.allCases[index]
    }

    private func selectedLinkColor() -> ProfileLinkColorScheme {
        guard let popup = linkColorPopup else { return overrides.linkColor }
        let index = popup.selectedTag - 1
        guard ProfileLinkColorScheme.allCases.indices.contains(index) else {
            return overrides.linkColor
        }
        return ProfileLinkColorScheme.allCases[index]
    }

    @objc private func backgroundFitChanged(_ sender: ClassicPopupButton) {
        overrides.backgroundImageFit = selectedFit()
    }

    @objc private func linkColorChanged(_ sender: ClassicPopupButton) {
        overrides.linkColor = selectedLinkColor()
    }

    @objc private func saveStyles() {
        let next = currentOverrides()
        overrides = next
        onSaveStyles?(next)
    }

    @objc private func closeSource() {
        onClose?()
    }
}
