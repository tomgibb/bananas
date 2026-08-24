import AppKit
import ChatCore
import ClassicUI

final class ConversationController: NSViewController, NSTextFieldDelegate {
    let buddy: Buddy
    var onSend: ((String) -> Void)?

    private var messages: [Message]
    private var appearance: Appearance
    private var transcript: NSTextView!
    private var composeField: NSTextField!

    init(buddy: Buddy, messages: [Message], appearance: Appearance) {
        self.buddy = buddy
        self.messages = messages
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
        renderTranscript()
    }

    func append(_ message: Message) {
        messages.append(message)
        renderTranscript()
        scrollToEnd()
    }

    func applyAppearance(_ appearance: Appearance) {
        let draft = composeField?.stringValue ?? ""
        self.appearance = appearance
        rebuild()
        composeField.stringValue = draft
        renderTranscript()
    }

    private func rebuild() {
        view.subviews.forEach { $0.removeFromSuperview() }

        let transcriptView = NSTextView()
        transcriptView.isEditable = false
        transcriptView.isSelectable = true
        transcriptView.isRichText = false
        transcriptView.drawsBackground = true
        transcriptView.textContainerInset = NSSize(width: 8, height: 8)
        transcriptView.textContainer?.lineFragmentPadding = 4
        transcriptView.isVerticallyResizable = true
        transcriptView.isHorizontallyResizable = false
        transcriptView.textContainer?.widthTracksTextView = true
        transcriptView.textContainer?.heightTracksTextView = false
        transcriptView.autoresizingMask = [.width]
        transcript = transcriptView

        let scroll: NSScrollView
        if appearance == .classic {
            let classic = ClassicScrollView()
            classic.hasVerticalScroller = true
            scroll = classic
            transcriptView.font = ClassicTypography.standard.body
            transcriptView.textColor = ClassicColors.standard.bodyText
            transcriptView.backgroundColor = ClassicColors.standard.controlBackground
        } else {
            let native = NSScrollView()
            native.borderType = .bezelBorder
            native.hasVerticalScroller = true
            native.autohidesScrollers = true
            native.translatesAutoresizingMaskIntoConstraints = false
            scroll = native
            transcriptView.font = NSFont.systemFont(ofSize: 13)
            transcriptView.textColor = .labelColor
            transcriptView.backgroundColor = .textBackgroundColor
        }
        scroll.documentView = transcriptView

        let field: NSTextField
        let send: NSButton
        if appearance == .classic {
            field = ClassicTextField()
            send = ClassicButton(title: "Send")
        } else {
            field = NSTextField()
            field.placeholderString = nil
            field.translatesAutoresizingMaskIntoConstraints = false
            field.font = NSFont.systemFont(ofSize: 13)
            send = NSButton(title: "Send", target: self, action: #selector(sendClicked))
            send.bezelStyle = .rounded
            send.keyEquivalent = "\r"
            send.translatesAutoresizingMaskIntoConstraints = false
        }
        field.delegate = self
        composeField = field
        send.target = self
        send.action = #selector(sendClicked)

        let pad: CGFloat = appearance == .classic ? 8 : 12
        let bottom: CGFloat = appearance == .classic ? 18 : 12
        view.addSubview(scroll)
        view.addSubview(field)
        view.addSubview(send)

        NSLayoutConstraint.activate([
            scroll.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: pad),
            scroll.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -pad),
            scroll.topAnchor.constraint(equalTo: view.topAnchor, constant: pad),

            field.leadingAnchor.constraint(equalTo: scroll.leadingAnchor),
            field.topAnchor.constraint(equalTo: scroll.bottomAnchor, constant: 8),
            field.bottomAnchor.constraint(equalTo: view.bottomAnchor, constant: -bottom),
            field.trailingAnchor.constraint(equalTo: send.leadingAnchor, constant: -8),

            send.trailingAnchor.constraint(equalTo: scroll.trailingAnchor),
            send.centerYAnchor.constraint(equalTo: field.centerYAnchor),
            send.widthAnchor.constraint(greaterThanOrEqualToConstant: 72),
        ])
    }

    func control(_ control: NSControl, textView: NSTextView, doCommandBy commandSelector: Selector) -> Bool {
        if commandSelector == #selector(NSResponder.insertNewline(_:)) {
            sendClicked()
            return true
        }
        return false
    }

    @objc private func sendClicked() {
        let text = composeField.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        composeField.stringValue = ""
        onSend?(text)
    }

    private func renderTranscript() {
        let lines = messages.map { message -> String in
            let name = message.direction == .outgoing ? "Me" : buddy.displayName.rawValue
            return "\(name): \(message.body)"
        }
        transcript.string = lines.joined(separator: "\n")
        if appearance == .classic {
            transcript.font = ClassicTypography.standard.body
            transcript.textColor = ClassicColors.standard.bodyText
        } else {
            transcript.font = NSFont.systemFont(ofSize: 13)
            transcript.textColor = .labelColor
        }
    }

    private func scrollToEnd() {
        transcript.scrollToEndOfDocument(nil)
    }
}
