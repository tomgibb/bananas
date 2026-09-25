import AppKit
import ChatCore
import ClassicUI

final class StatusController: NSViewController {
    var onChoose: ((Presence) -> Void)?

    private var appearance: Appearance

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

    private func rebuild() {
        view.subviews.forEach { $0.removeFromSuperview() }
        let classic = appearance == .classic
        let caption = label("Your friends will see this status.")
        let online = button("Online", tag: 1)
        let away = button("Away", tag: 2)
        let busy = button("Busy", tag: 3)
        if classic {
            ClassicLayout.installDialog([
                ClassicLayout.wrappingLabel("Your friends will see this status."),
                online,
                away,
                busy,
            ], in: view)
        } else {
            let stack = NSStackView(views: [caption, online, away, busy])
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
                caption.widthAnchor.constraint(equalTo: stack.widthAnchor),
            ])
        }
    }

    @objc private func choose(_ sender: NSButton) {
        let presence: Presence
        switch sender.tag {
        case 2: presence = .away
        case 3: presence = .busy
        default: presence = .online
        }
        onChoose?(presence)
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

    private func button(_ title: String, tag: Int) -> NSButton {
        let button: NSButton
        if appearance == .classic {
            button = ClassicButton(title: title)
        } else {
            button = NSButton(title: title, target: nil, action: nil)
            button.bezelStyle = .rounded
            button.translatesAutoresizingMaskIntoConstraints = false
        }
        button.tag = tag
        button.target = self
        button.action = #selector(choose(_:))
        return button
    }
}
