import AppKit
import ChatCore
import ClassicUI

final class StatusController: NSViewController, NSTextFieldDelegate {
    var onChoose: ((Presence, String) -> Void)?
    var onSaveMessage: ((String) -> Void)?

    private var appearance: Appearance
    private var message: String
    private var messageField: NSTextField!

    init(appearance: Appearance, message: String) {
        self.appearance = appearance
        self.message = message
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
        message = messageField?.stringValue ?? message
        self.appearance = appearance
        rebuild()
    }

    private func rebuild() {
        let text = messageField?.stringValue ?? message
        view.subviews.forEach { $0.removeFromSuperview() }
        let classic = appearance == .classic
        messageField = field(value: text)
        let online = button("Online", tag: 1)
        let away = button("Away", tag: 2)
        let busy = button("Busy", tag: 3)
        let save = actionButton("Save")
        save.keyEquivalent = "\r"
        save.target = self
        save.action = #selector(saveClicked)
        let cancel = actionButton("Cancel")
        cancel.keyEquivalent = "\u{1b}"
        cancel.target = self
        cancel.action = #selector(cancelClicked)
        let buttons = classic
            ? ClassicLayout.buttonRow(secondary: cancel, primary: save)
            : nativeButtonRow(save, cancel)
        if classic {
            ClassicLayout.installDialog([
                ClassicLayout.wrappingLabel("Your friends will see this status."),
                online,
                away,
                busy,
                ClassicLayout.labeledField("Away message", messageField),
                buttons,
            ], in: view)
        } else {
            let stack = NSStackView(views: [
                label("Your friends will see this status."),
                online,
                away,
                busy,
                label("Away message"),
                messageField,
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
                messageField.widthAnchor.constraint(equalTo: stack.widthAnchor),
                buttons.widthAnchor.constraint(equalTo: stack.widthAnchor),
            ])
        }
        view.window?.defaultButtonCell = save.cell as? NSButtonCell
    }

    private func nativeButtonRow(_ save: NSButton, _ cancel: NSButton) -> NSView {
        let spacer = NSView()
        spacer.setContentHuggingPriority(.defaultLow, for: .horizontal)
        let buttons = NSStackView(views: [spacer, cancel, save])
        buttons.orientation = .horizontal
        buttons.spacing = 8
        return buttons
    }

    @objc private func choose(_ sender: NSButton) {
        let presence: Presence
        switch sender.tag {
        case 2: presence = .away
        case 3: presence = .busy
        default: presence = .online
        }
        onChoose?(presence, trimmedMessage())
    }

    @objc private func saveClicked() {
        onSaveMessage?(trimmedMessage())
    }

    @objc private func cancelClicked() {
        view.window?.close()
    }

    private func trimmedMessage() -> String {
        messageField.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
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

    private func field(value: String) -> NSTextField {
        let field: NSTextField
        if appearance == .classic {
            field = ClassicTextField(placeholder: "Away message")
        } else {
            field = NSTextField()
            field.placeholderString = "Away message"
            field.translatesAutoresizingMaskIntoConstraints = false
        }
        field.stringValue = value
        field.delegate = self
        return field
    }

    private func button(_ title: String, tag: Int) -> NSButton {
        let button = actionButton(title)
        button.tag = tag
        button.target = self
        button.action = #selector(choose(_:))
        return button
    }

    private func actionButton(_ title: String) -> NSButton {
        if appearance == .classic {
            return ClassicButton(title: title)
        }
        let button = NSButton(title: title, target: nil, action: nil)
        button.bezelStyle = .rounded
        button.translatesAutoresizingMaskIntoConstraints = false
        return button
    }
}
