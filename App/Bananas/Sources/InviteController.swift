import AppKit
import ChatCore
import ClassicUI

final class InviteController: NSViewController {
    var onCreate: (() -> Void)?

    private var appearance: Appearance
    private var invite: Invite?
    private var errorText = ""
    private var busy = false
    private var tokenField: NSTextField!
    private var statusLabel: NSTextField!
    private var copyButton: NSButton!

    init(appearance: Appearance) {
        self.appearance = appearance
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func loadView() {
        view = NSView()
        rebuild()
    }

    func applyAppearance(_ appearance: Appearance) {
        self.appearance = appearance
        rebuild()
    }

    func setBusy(_ busy: Bool) {
        self.busy = busy
        if busy {
            errorText = ""
            invite = nil
        }
        rebuild()
    }

    func setInvite(_ invite: Invite) {
        busy = false
        errorText = ""
        self.invite = invite
        rebuild()
    }

    func setError(_ message: String) {
        busy = false
        errorText = message
        rebuild()
    }

    private func rebuild() {
        let token = invite?.shareText ?? tokenField?.stringValue ?? ""
        view.subviews.forEach { $0.removeFromSuperview() }

        let classic = appearance == .classic
        tokenField = field(value: token)
        tokenField.isEditable = false
        tokenField.isSelectable = true

        copyButton = button("Copy")
        copyButton.keyEquivalent = "\r"
        copyButton.target = self
        copyButton.action = #selector(copyClicked)
        copyButton.isEnabled = !(invite?.shareText.isEmpty ?? true)

        let again = button("New Token")
        again.target = self
        again.action = #selector(createClicked)
        again.isEnabled = !busy

        let close = button("Close")
        close.keyEquivalent = "\u{1b}"
        close.target = self
        close.action = #selector(closeClicked)

        let buttons = classic
            ? classicButtonRow(again: again, copy: copyButton, close: close)
            : nativeButtonRow(again: again, copy: copyButton, close: close)

        let prompt = "Copy this token and share it however you like. Your friend pastes it when creating an account."
        let status = statusMessage()
        statusLabel = classic ? ClassicLayout.errorLabel() : makeStatusLabel()
        statusLabel.stringValue = status
        statusLabel.isHidden = status.isEmpty
        statusLabel.textColor = busy || errorText.isEmpty
            ? (classic ? ClassicColors.standard.bodyText : .secondaryLabelColor)
            : (classic ? ClassicColors.standard.errorText : .systemRed)

        if classic {
            ClassicLayout.installDialog([
                ClassicLayout.wrappingLabel(prompt),
                ClassicLayout.labeledField("Token", tokenField),
                statusLabel,
                buttons,
            ], in: view)
        } else {
            let stack = NSStackView(views: [
                label(prompt),
                labeled("Token", tokenField),
                statusLabel,
                buttons,
            ])
            stack.orientation = .vertical
            stack.alignment = .leading
            stack.spacing = 10
            stack.translatesAutoresizingMaskIntoConstraints = false
            view.addSubview(stack)
            NSLayoutConstraint.activate([
                stack.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 20),
                stack.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -20),
                stack.topAnchor.constraint(equalTo: view.topAnchor, constant: 20),
                stack.bottomAnchor.constraint(lessThanOrEqualTo: view.bottomAnchor, constant: -20),
                tokenField.widthAnchor.constraint(equalTo: stack.widthAnchor),
                statusLabel.widthAnchor.constraint(equalTo: stack.widthAnchor),
                buttons.widthAnchor.constraint(equalTo: stack.widthAnchor),
            ])
        }
        view.window?.defaultButtonCell = copyButton.isEnabled
            ? (copyButton.cell as? NSButtonCell)
            : nil
    }

    private func statusMessage() -> String {
        if busy { return "Getting token…" }
        if !errorText.isEmpty { return errorText }
        if let expires = invite?.expiresAt {
            let formatter = DateFormatter()
            formatter.dateStyle = .medium
            formatter.timeStyle = .short
            return "Expires \(formatter.string(from: expires))."
        }
        if invite != nil { return "Ready to copy." }
        return ""
    }

    private func classicButtonRow(again: NSButton, copy: NSButton, close: NSButton) -> NSView {
        let spacer = NSView()
        spacer.setContentHuggingPriority(.defaultLow, for: .horizontal)
        let row = NSStackView(views: [spacer, again, copy, close])
        row.orientation = .horizontal
        row.spacing = ClassicMetrics.standard.buttonGap
        row.alignment = .centerY
        row.translatesAutoresizingMaskIntoConstraints = false
        return row
    }

    private func nativeButtonRow(again: NSButton, copy: NSButton, close: NSButton) -> NSView {
        let spacer = NSView()
        spacer.setContentHuggingPriority(.defaultLow, for: .horizontal)
        let buttons = NSStackView(views: [spacer, again, close, copy])
        buttons.orientation = .horizontal
        buttons.spacing = 8
        buttons.alignment = .centerY
        return buttons
    }

    @objc private func createClicked() {
        guard !busy else { return }
        setBusy(true)
        onCreate?()
    }

    @objc private func copyClicked() {
        let text = invite?.shareText ?? tokenField.stringValue
        guard !text.isEmpty else { return }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
        statusLabel?.stringValue = "Copied."
        statusLabel?.isHidden = false
        statusLabel?.textColor = appearance == .classic
            ? ClassicColors.standard.bodyText
            : .secondaryLabelColor
    }

    @objc private func closeClicked() {
        view.window?.close()
    }

    private func labeled(_ title: String, _ field: NSView) -> NSView {
        let caption = label(title)
        let stack = NSStackView(views: [caption, field])
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = ClassicMetrics.standard.labelSpacing
        stack.translatesAutoresizingMaskIntoConstraints = false
        field.widthAnchor.constraint(equalTo: stack.widthAnchor).isActive = true
        return stack
    }

    private func label(_ text: String) -> NSTextField {
        if appearance == .classic {
            let field = ClassicLabel(text)
            field.lineBreakMode = .byWordWrapping
            field.maximumNumberOfLines = 4
            field.usesSingleLineMode = false
            field.font = ClassicTypography.standard.body
            field.textColor = ClassicColors.standard.bodyText
            return field
        }
        let field = NSTextField(labelWithString: text)
        field.lineBreakMode = .byWordWrapping
        field.maximumNumberOfLines = 4
        field.font = NSFont.systemFont(ofSize: 13)
        return field
    }

    private func makeStatusLabel() -> NSTextField {
        if appearance == .classic {
            let field = ClassicLayout.wrappingLabel("")
            field.font = ClassicTypography.standard.body
            return field
        }
        let field = NSTextField(wrappingLabelWithString: "")
        field.maximumNumberOfLines = 0
        field.lineBreakMode = .byWordWrapping
        field.setContentCompressionResistancePriority(.required, for: .vertical)
        field.font = NSFont.systemFont(ofSize: 13)
        return field
    }

    private func field(value: String) -> NSTextField {
        let field: NSTextField
        if appearance == .classic {
            field = ClassicTextField(placeholder: "Token")
        } else {
            field = NSTextField()
            field.placeholderString = "Token"
            field.translatesAutoresizingMaskIntoConstraints = false
        }
        field.stringValue = value
        return field
    }

    private func button(_ title: String) -> NSButton {
        if appearance == .classic {
            return ClassicButton(title: title)
        }
        let button = NSButton(title: title, target: nil, action: nil)
        button.bezelStyle = .rounded
        button.translatesAutoresizingMaskIntoConstraints = false
        return button
    }
}
