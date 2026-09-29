import AppKit
import ChatCore
import ChatXMPP
import ClassicUI

final class AddFriendController: NSViewController, NSTextFieldDelegate {
    var onAdd: ((Username) -> Void)?

    private var appearance: Appearance
    private let promptText: String
    private let actionTitle: String
    private let busyText: String
    private var errorText = ""
    private var busy = false
    private var usernameField: NSTextField!
    private var errorLabel: NSTextField!

    init(
        appearance: Appearance,
        prompt: String = "Enter a username.",
        actionTitle: String = "Add",
        busyText: String = "Adding friend…"
    ) {
        self.appearance = appearance
        self.promptText = prompt
        self.actionTitle = actionTitle
        self.busyText = busyText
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

    func setError(_ message: String) {
        busy = false
        errorText = message
        applyErrorText(message, isStatus: false)
    }

    func setBusy(_ busy: Bool) {
        self.busy = busy
        if busy {
            errorText = ""
            applyErrorText(busyText, isStatus: true)
        }
    }

    private func applyErrorText(_ message: String, isStatus: Bool) {
        errorLabel?.stringValue = message
        errorLabel?.isHidden = message.isEmpty
        errorLabel?.textColor = isStatus
            ? (appearance == .classic ? ClassicColors.standard.bodyText : .secondaryLabelColor)
            : (appearance == .classic ? ClassicColors.standard.errorText : .systemRed)
    }

    private func rebuild() {
        let username = usernameField?.stringValue ?? ""
        view.subviews.forEach { $0.removeFromSuperview() }

        let classic = appearance == .classic
        usernameField = field(placeholder: "Username", value: username)
        let add = button(actionTitle)
        add.keyEquivalent = "\r"
        add.target = self
        add.action = #selector(submit)
        let cancel = button("Cancel")
        cancel.keyEquivalent = "\u{1b}"
        cancel.target = self
        cancel.action = #selector(cancelClicked)
        let buttons = classic
            ? ClassicLayout.buttonRow(secondary: cancel, primary: add)
            : nativeButtonRow(add, cancel)

        if classic {
            errorLabel = ClassicLayout.errorLabel()
            applyErrorText(errorText, isStatus: false)
            ClassicLayout.installDialog([
                ClassicLayout.wrappingLabel(promptText),
                ClassicLayout.labeledField("Username", usernameField),
                errorLabel,
                buttons,
            ], in: view)
        } else {
            errorLabel = makeErrorLabel()
            applyErrorText(errorText, isStatus: false)
            let stack = NSStackView(views: [
                label(promptText),
                labeled("Username", usernameField),
                errorLabel,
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
                usernameField.widthAnchor.constraint(equalTo: stack.widthAnchor),
                errorLabel.widthAnchor.constraint(equalTo: stack.widthAnchor),
                buttons.widthAnchor.constraint(equalTo: stack.widthAnchor),
            ])
        }
        view.window?.defaultButtonCell = add.cell as? NSButtonCell
    }

    private func nativeButtonRow(_ add: NSButton, _ cancel: NSButton) -> NSView {
        let spacer = NSView()
        spacer.setContentHuggingPriority(.defaultLow, for: .horizontal)
        let buttons = NSStackView(views: [spacer, cancel, add])
        buttons.orientation = .horizontal
        buttons.spacing = 8
        buttons.alignment = .centerY
        return buttons
    }

    @objc private func cancelClicked() {
        view.window?.close()
    }

    @objc private func submit() {
        guard !busy else { return }
        var raw = usernameField.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
        if let at = raw.firstIndex(of: "@") {
            let domain = String(raw[raw.index(after: at)...]).lowercased()
            raw = String(raw[..<at])
            if !domain.isEmpty, domain != MessagingEndpoint.production.domain {
                setError("Enter a username only.")
                return
            }
        }
        switch Username.validate(raw) {
        case .valid(let username):
            setBusy(true)
            onAdd?(username)
        case .empty:
            setError("Enter a username.")
        case .tooShort:
            setError("Usernames are at least 3 characters.")
        case .tooLong:
            setError("Usernames are at most 20 characters.")
        case .invalidGrammar:
            setError("Usernames are lowercase letters, numbers, and underscore.")
        case .reserved:
            setError("That username is reserved.")
        }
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
            field.maximumNumberOfLines = 3
            field.usesSingleLineMode = false
            field.font = ClassicTypography.standard.body
            field.textColor = ClassicColors.standard.bodyText
            return field
        }
        let field = NSTextField(labelWithString: text)
        field.lineBreakMode = .byWordWrapping
        field.maximumNumberOfLines = 3
        field.font = NSFont.systemFont(ofSize: 13)
        return field
    }

    private func makeErrorLabel() -> NSTextField {
        if appearance == .classic {
            let field = ClassicLayout.errorLabel()
            field.isHidden = false
            field.textColor = ClassicColors.standard.errorText
            return field
        }
        let field = NSTextField(wrappingLabelWithString: "")
        field.maximumNumberOfLines = 0
        field.lineBreakMode = .byWordWrapping
        field.setContentCompressionResistancePriority(.required, for: .vertical)
        field.font = NSFont.systemFont(ofSize: 13)
        return field
    }

    private func field(placeholder: String, value: String) -> NSTextField {
        let field: NSTextField
        if appearance == .classic {
            field = ClassicTextField(placeholder: placeholder)
        } else {
            field = NSTextField()
            field.placeholderString = placeholder
            field.translatesAutoresizingMaskIntoConstraints = false
        }
        field.stringValue = value
        field.delegate = self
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
