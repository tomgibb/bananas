import AppKit
import ChatCore
import ClassicUI

final class ConversationController: NSViewController, NSTextFieldDelegate {
    private static let linkDetector = try? NSDataDetector(
        types: NSTextCheckingResult.CheckingType.link.rawValue
    )

    let buddy: Buddy
    var onSend: ((String) -> Void)?
    var onViewProfile: (() -> Void)?

    private var messages: [Message]
    private var appearance: Appearance
    private var transcript: NSTextView!
    private var composeField: NSTextField!
    private var pinTranscriptToEnd = false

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
        scrollTranscriptToEnd()
    }

    func scrollTranscriptToEnd() {
        guard transcript != nil else { return }
        pinTranscriptToEnd = true
        scrollToEnd()
        view.layoutSubtreeIfNeeded()
        scrollToEnd()
        DispatchQueue.main.async { [weak self] in
            self?.scrollToEnd()
            self?.pinTranscriptToEnd = false
        }
    }

    override func viewDidLayout() {
        super.viewDidLayout()
        if pinTranscriptToEnd {
            scrollToEnd()
        }
    }

    func focusComposeField() {
        guard let composeField else { return }
        view.window?.makeFirstResponder(composeField)
    }

    func append(_ message: Message) {
        if messages.contains(where: { existing in
            existing.id == message.id
                || (existing.stanzaID != nil && existing.stanzaID == message.stanzaID)
        }) {
            return
        }
        messages.append(message)
        renderTranscript()
        scrollTranscriptToEnd()
    }

    func applyAppearance(_ appearance: Appearance) {
        let draft = composeField?.stringValue ?? ""
        self.appearance = appearance
        rebuild()
        composeField.stringValue = draft
        renderTranscript()
        scrollTranscriptToEnd()
    }

    private func rebuild() {
        view.subviews.forEach { $0.removeFromSuperview() }

        let storage = NSTextStorage()
        let layoutManager = NSLayoutManager()
        storage.addLayoutManager(layoutManager)
        let container = NSTextContainer(size: NSSize(
            width: 0,
            height: CGFloat.greatestFiniteMagnitude
        ))
        container.lineFragmentPadding = 0
        container.widthTracksTextView = true
        container.heightTracksTextView = false
        layoutManager.addTextContainer(container)

        let transcriptView: NSTextView
        if appearance == .classic {
            transcriptView = ClassicTextView(frame: .zero, textContainer: container)
        } else {
            transcriptView = NSTextView(frame: .zero, textContainer: container)
        }
        transcriptView.isEditable = false
        transcriptView.isSelectable = true
        transcriptView.isRichText = true
        transcriptView.drawsBackground = true
        transcriptView.textContainerInset = NSSize(
            width: ClassicMetrics.standard.fieldInset,
            height: ClassicMetrics.standard.fieldInset
        )
        transcriptView.isVerticallyResizable = true
        transcriptView.isHorizontallyResizable = false
        transcriptView.minSize = NSSize(width: 0, height: 0)
        transcriptView.maxSize = NSSize(
            width: CGFloat.greatestFiniteMagnitude,
            height: CGFloat.greatestFiniteMagnitude
        )
        transcriptView.autoresizingMask = [.width]
        transcriptView.linkTextAttributes = [
            .foregroundColor: NSColor.linkColor,
            .underlineStyle: NSUnderlineStyle.single.rawValue,
        ]
        transcript = transcriptView

        let scroll: NSScrollView
        if appearance == .classic {
            let classic = ClassicScrollView()
            classic.hasVerticalScroller = true
            scroll = classic
            let font = ClassicTypography.charcoal(ofSize: ClassicTypeTuning.chatSize)
            transcriptView.font = font
            transcriptView.textColor = ClassicColors.standard.bodyText
            transcriptView.backgroundColor = ClassicColors.standard.controlBackground
            var typing = transcriptView.typingAttributes
            typing[.font] = font
            typing[.foregroundColor] = ClassicColors.standard.bodyText
            if ClassicTypeTuning.chatTracking != 0 {
                typing[.kern] = ClassicTypeTuning.chatTracking
            } else {
                typing.removeValue(forKey: .kern)
            }
            transcriptView.typingAttributes = typing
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
        let profile: NSButton
        let send: NSButton
        if appearance == .classic {
            field = ClassicTextField()
            field.font = ClassicTypography.charcoal(ofSize: ClassicTypeTuning.chatSize)
            (field as? ClassicTextField)?.letterSpacing = ClassicTypeTuning.chatTracking
            profile = ClassicButton(title: "Profile")
            send = ClassicButton(title: "Send")
        } else {
            field = NSTextField()
            field.placeholderString = nil
            field.translatesAutoresizingMaskIntoConstraints = false
            field.font = NSFont.systemFont(ofSize: 13)
            profile = NSButton(title: "Profile", target: self, action: #selector(profileClicked))
            profile.bezelStyle = .rounded
            profile.translatesAutoresizingMaskIntoConstraints = false
            send = NSButton(title: "Send", target: self, action: #selector(sendClicked))
            send.bezelStyle = .rounded
            send.keyEquivalent = "\r"
            send.translatesAutoresizingMaskIntoConstraints = false
        }
        field.delegate = self
        composeField = field
        profile.target = self
        profile.action = #selector(profileClicked)
        send.target = self
        send.action = #selector(sendClicked)

        let pad: CGFloat = appearance == .classic ? ClassicMetrics.standard.contentInset : 12
        let bottom: CGFloat = appearance == .classic
            ? ClassicMetrics.standard.contentInset + ClassicMetrics.standard.growBoxSize
            : 12
        view.addSubview(scroll)
        view.addSubview(profile)
        view.addSubview(field)
        view.addSubview(send)

        NSLayoutConstraint.activate([
            scroll.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: pad),
            scroll.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -pad),
            scroll.topAnchor.constraint(equalTo: view.topAnchor, constant: pad),

            profile.leadingAnchor.constraint(equalTo: scroll.leadingAnchor),
            profile.centerYAnchor.constraint(equalTo: field.centerYAnchor),

            field.leadingAnchor.constraint(
                equalTo: profile.trailingAnchor,
                constant: ClassicMetrics.standard.buttonGap
            ),
            field.topAnchor.constraint(equalTo: scroll.bottomAnchor, constant: ClassicMetrics.standard.spacingSmall),
            field.bottomAnchor.constraint(equalTo: view.bottomAnchor, constant: -bottom),
            field.trailingAnchor.constraint(equalTo: send.leadingAnchor, constant: -ClassicMetrics.standard.buttonGap),

            send.trailingAnchor.constraint(equalTo: scroll.trailingAnchor),
            send.centerYAnchor.constraint(equalTo: field.centerYAnchor),
        ])
    }

    func control(_ control: NSControl, textView: NSTextView, doCommandBy commandSelector: Selector) -> Bool {
        if commandSelector == #selector(NSResponder.insertNewline(_:)) {
            sendClicked()
            return true
        }
        return false
    }

    @objc private func profileClicked() {
        onViewProfile?()
    }

    @objc private func sendClicked() {
        let text = composeField.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        composeField.stringValue = ""
        onSend?(text)
    }

    private func renderTranscript() {
        let meColor = ClassicColors.rgb(0, 128, 128) // teal
        let themColor = ClassicColors.rgb(0xFF, 0x7E, 0x79) // newport red
        let bodyColor: NSColor = appearance == .classic
            ? ClassicColors.standard.bodyText
            : .labelColor
        let failedColor: NSColor = appearance == .classic
            ? ClassicColors.standard.errorText
            : .systemRed

        let font: NSFont = appearance == .classic
            ? ClassicTypography.charcoal(ofSize: ClassicTypeTuning.chatSize)
            : NSFont.systemFont(ofSize: 13)
        let tracking = appearance == .classic ? ClassicTypeTuning.chatTracking : 0
        let rendered = NSMutableAttributedString()
        for (index, message) in messages.enumerated() {
            if index > 0 {
                rendered.append(NSAttributedString(string: "\n"))
            }
            let outgoing = message.direction == .outgoing
            let name = outgoing ? "Me" : buddy.displayName.rawValue
            let nameColor = outgoing ? meColor : themColor
            var nameAttrs: [NSAttributedString.Key: Any] = [
                .font: font,
                .foregroundColor: nameColor,
            ]
            if tracking != 0 {
                nameAttrs[.kern] = tracking
            }
            rendered.append(NSAttributedString(
                string: "\(name): ",
                attributes: nameAttrs
            ))
            var body = message.body
            var color = bodyColor
            if message.state == .failed {
                body += " (not sent)"
                color = failedColor
            }
            var bodyAttrs: [NSAttributedString.Key: Any] = [
                .font: font,
                .foregroundColor: color,
            ]
            if tracking != 0 {
                bodyAttrs[.kern] = tracking
            }
            let renderedBody = NSMutableAttributedString(
                string: body,
                attributes: bodyAttrs
            )
            Self.linkDetector?.enumerateMatches(
                in: message.body,
                range: NSRange(location: 0, length: (message.body as NSString).length)
            ) { result, _, _ in
                guard let result, let url = result.url else { return }
                renderedBody.addAttribute(.link, value: url, range: result.range)
            }
            rendered.append(renderedBody)
        }
        transcript.textStorage?.setAttributedString(rendered)
    }

    func updateSendState(_ id: MessageID, _ state: MessageSendState) {
        guard let index = messages.firstIndex(where: { $0.id == id }) else { return }
        let previous = messages[index].state
        messages[index].state = state
        guard previous == .failed || state == .failed else { return }
        renderTranscript()
        scrollTranscriptToEnd()
    }

    private func scrollToEnd() {
        guard let transcript else { return }
        if let layoutManager = transcript.layoutManager, let container = transcript.textContainer {
            layoutManager.ensureLayout(for: container)
        }
        let length = (transcript.string as NSString).length
        if length > 0 {
            transcript.scrollRangeToVisible(NSRange(location: max(0, length - 1), length: 1))
        }
        guard let scrollView = transcript.enclosingScrollView else { return }
        let clipView = scrollView.contentView
        let insets = scrollView.contentInsets
        let y = max(
            -insets.top,
            transcript.frame.height - clipView.bounds.height + insets.bottom
        )
        clipView.scroll(to: NSPoint(x: 0, y: y))
        scrollView.reflectScrolledClipView(clipView)
    }
}
