import AppKit
import ChatCore
import ClassicUI

final class AccountController: NSViewController, NSTextFieldDelegate {
    var onSignIn: ((Username, String) -> Void)?
    var onCreateAccount: ((String, Username, DisplayName, String) -> Void)?

    private var appearance: Appearance
    private var creating = false
    private var errorText = ""
    private var busy = false

    private var usernameField: NSTextField!
    private var passwordField: NSSecureTextField!
    private var inviteField: NSTextField!
    private var nameField: NSTextField!
    private var errorLabel: NSTextField!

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

    func setError(_ message: String) {
        busy = false
        errorText = message
        applyErrorText(message, isStatus: false)
        fitWindow()
    }

    func setBusy(_ busy: Bool) {
        self.busy = busy
        if busy {
            errorText = ""
            applyErrorText(creating ? "Creating account…" : "Signing in…", isStatus: true)
        }
        fitWindow()
    }

    private func applyErrorText(_ message: String, isStatus: Bool) {
        errorLabel?.stringValue = message
        errorLabel?.isHidden = message.isEmpty
        errorLabel?.textColor = isStatus
            ? (appearance == .classic ? ClassicColors.standard.bodyText : .secondaryLabelColor)
            : (appearance == .classic ? ClassicColors.standard.errorText : .systemRed)
    }

    private func rebuild() {
        let username = usernameField?.stringValue ?? AppPreferences.lastUsername
        let password = passwordField?.stringValue ?? ""
        let invite = inviteField?.stringValue ?? ""
        let name: String
        if let existing = nameField?.stringValue {
            name = existing
        } else if creating {
            name = ""
        } else if let user = Username(username) {
            name = AppPreferences.displayName(for: user)
        } else {
            name = ""
        }
        view.subviews.forEach { $0.removeFromSuperview() }

        let classic = appearance == .classic
        let banner = SignInBannerView.contained(look: appearance)
        usernameField = field(placeholder: "Username", value: username, secure: false)
        passwordField = field(placeholder: "Password", value: password, secure: true) as? NSSecureTextField ?? ClassicSecureTextField()
        inviteField = field(placeholder: "Invite", value: invite, secure: false)
        nameField = field(placeholder: "Display name", value: name, secure: false)

        let submit = button(creating ? "Create Account" : "Sign In")
        submit.keyEquivalent = "\r"
        submit.target = self
        submit.action = #selector(submitForm)
        let toggle = button(creating ? "Sign In" : "Create Account")
        toggle.target = self
        toggle.action = #selector(toggleMode)

        if classic {
            errorLabel = ClassicLayout.errorLabel()
            applyErrorText(errorText, isStatus: false)
            var rows: [NSView] = [
                banner,
                ClassicLayout.labeledField("Username", usernameField),
                ClassicLayout.labeledField("Password", passwordField),
            ]
            if creating {
                rows.append(ClassicLayout.labeledField("Invite", inviteField))
                rows.append(ClassicLayout.labeledField("Name", nameField))
            }
            rows.append(errorLabel)
            rows.append(ClassicLayout.buttonRow(secondary: toggle, primary: submit))
            ClassicLayout.installDialog(rows, in: view)
        } else {
            errorLabel = makeErrorLabel()
            applyErrorText(errorText, isStatus: false)
            var rows: [NSView] = [
                banner,
                labeled("Username", usernameField),
                labeled("Password", passwordField),
            ]
            if creating {
                rows.append(labeled("Invite", inviteField))
                rows.append(labeled("Name", nameField))
            }
            rows.append(errorLabel)
            rows.append(makeNativeButtons(submit: submit, toggle: toggle))
            let stack = NSStackView(views: rows)
            stack.orientation = .vertical
            stack.alignment = .leading
            stack.spacing = 10
            stack.translatesAutoresizingMaskIntoConstraints = false
            stack.setContentHuggingPriority(.required, for: .vertical)
            view.addSubview(stack)
            var constraints: [NSLayoutConstraint] = [
                stack.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 20),
                stack.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -20),
                stack.topAnchor.constraint(equalTo: view.topAnchor, constant: 20),
                stack.bottomAnchor.constraint(equalTo: view.bottomAnchor, constant: -20),
            ]
            for arranged in stack.arrangedSubviews where !(arranged is NSButton) {
                constraints.append(arranged.widthAnchor.constraint(equalTo: stack.widthAnchor))
            }
            NSLayoutConstraint.activate(constraints)
        }
        view.window?.defaultButtonCell = submit.cell as? NSButtonCell
        wireTabOrder()
        fitWindow()
    }

    private func wireTabOrder() {
        if creating {
            usernameField.nextKeyView = passwordField
            passwordField.nextKeyView = inviteField
            inviteField.nextKeyView = nameField
            nameField.nextKeyView = usernameField
        } else {
            usernameField.nextKeyView = passwordField
            passwordField.nextKeyView = usernameField
        }
        DispatchQueue.main.async { [weak self] in
            guard let self, let window = self.view.window else { return }
            window.autorecalculatesKeyViewLoop = false
            window.initialFirstResponder = self.usernameField
            if window.firstResponder == window || window.firstResponder is NSWindow {
                window.makeFirstResponder(self.usernameField)
            }
        }
    }

    private func makeNativeButtons(submit: NSButton, toggle: NSButton) -> NSView {
        let row = NSStackView(views: [toggle, submit])
        row.orientation = .horizontal
        row.spacing = 8
        row.alignment = .centerY
        let spacer = NSView()
        spacer.setContentHuggingPriority(.defaultLow, for: .horizontal)
        row.insertArrangedSubview(spacer, at: 0)
        return row
    }

    func preferredContentSize() -> NSSize {
        view.layoutSubtreeIfNeeded()
        let height = max(ceil(view.fittingSize.height), 1)
        let width = appearance == .classic ? ClassicMetrics.standard.dialogWidth : 300
        return NSSize(width: width, height: height)
    }

    private func fitWindow() {
        guard view.window != nil else { return }
        (view.window?.windowController as? AppWindowController)?.setBodySize(preferredContentSize())
    }

    @objc private func toggleMode() {
        creating.toggle()
        rebuild()
    }

    @objc private func submitForm() {
        guard !busy else { return }
        switch Username.validate(usernameField.stringValue) {
        case .valid(let username):
            let password = passwordField.stringValue
            guard !password.isEmpty else {
                setError("Enter a password.")
                return
            }
            if creating {
                let inviteRaw = inviteField.stringValue
                let invite = InviteToken.normalize(inviteRaw)
                guard !invite.isEmpty else {
                    setError("An invite is required.")
                    return
                }
                guard InviteToken.allowsRegistration(inviteRaw) else {
                    setError("That invite is for adding a contact only, not creating an account.")
                    return
                }
                guard let name = DisplayName(nameField.stringValue) else {
                    setError("Enter a display name.")
                    return
                }
                setBusy(true)
                onCreateAccount?(invite, username, name, password)
            } else {
                setBusy(true)
                onSignIn?(username, password)
            }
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

    private func label(_ text: String, bold: Bool = false) -> NSTextField {
        if appearance == .classic {
            let field = ClassicLabel(text)
            field.lineBreakMode = .byWordWrapping
            field.maximumNumberOfLines = 3
            field.usesSingleLineMode = false
            field.font = bold ? ClassicTypography.standard.title : ClassicTypography.standard.body
            field.textColor = ClassicColors.standard.bodyText
            return field
        }
        let field = NSTextField(labelWithString: text)
        field.lineBreakMode = .byWordWrapping
        field.maximumNumberOfLines = 3
        field.font = bold ? NSFont.systemFont(ofSize: 15, weight: .semibold) : NSFont.systemFont(ofSize: 13)
        return field
    }

    private func makeErrorLabel() -> NSTextField {
        if appearance == .classic {
            let field = ClassicLayout.errorLabel()
            field.preferredMaxLayoutWidth = 268
            field.isHidden = false
            field.textColor = ClassicColors.standard.errorText
            return field
        }
        let field = NSTextField(wrappingLabelWithString: "")
        field.maximumNumberOfLines = 0
        field.lineBreakMode = .byWordWrapping
        field.setContentCompressionResistancePriority(.required, for: .vertical)
        field.preferredMaxLayoutWidth = 268
        field.font = NSFont.systemFont(ofSize: 13)
        return field
    }

    private func field(placeholder: String, value: String, secure: Bool) -> NSTextField {
        let field: NSTextField
        if appearance == .classic {
            field = secure ? ClassicSecureTextField(placeholder: placeholder) : ClassicTextField(placeholder: placeholder)
        } else if secure {
            let secureField = NSSecureTextField()
            secureField.placeholderString = placeholder
            secureField.translatesAutoresizingMaskIntoConstraints = false
            field = secureField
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
