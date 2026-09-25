import AppKit
import ChatCore
import ClassicUI

/// Scrollable, selectable dump of sign-in and connection failures.
final class ErrorLogController: NSViewController {
    private var appearance: Appearance
    private var log = ""
    private var textView: NSTextView!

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
        render()
    }

    func applyAppearance(_ appearance: Appearance) {
        self.appearance = appearance
        rebuild()
        render()
    }

    func append(title: String, body: String) {
        let stamp = Self.stamp.string(from: Date())
        let block = "—— \(title) — \(stamp) ——\n\(body)\n\n"
        log += block
        if isViewLoaded {
            render()
            textView.scrollToEndOfDocument(nil)
        }
    }

    private func rebuild() {
        view.subviews.forEach { $0.removeFromSuperview() }

        let transcript = NSTextView()
        transcript.isEditable = false
        transcript.isSelectable = true
        transcript.isRichText = false
        transcript.drawsBackground = true
        transcript.textContainerInset = NSSize(
            width: ClassicMetrics.standard.fieldInset,
            height: ClassicMetrics.standard.fieldInset
        )
        transcript.textContainer?.lineFragmentPadding = 0
        transcript.isVerticallyResizable = true
        transcript.isHorizontallyResizable = false
        transcript.textContainer?.widthTracksTextView = true
        transcript.textContainer?.heightTracksTextView = false
        transcript.autoresizingMask = [.width]
        textView = transcript

        let scroll: NSScrollView
        if appearance == .classic {
            let classic = ClassicScrollView()
            classic.hasVerticalScroller = true
            scroll = classic
            transcript.backgroundColor = ClassicColors.standard.controlBackground
        } else {
            let native = NSScrollView()
            native.borderType = .bezelBorder
            native.hasVerticalScroller = true
            native.autohidesScrollers = true
            native.translatesAutoresizingMaskIntoConstraints = false
            scroll = native
            transcript.backgroundColor = .textBackgroundColor
        }
        scroll.documentView = transcript

        let pad: CGFloat = appearance == .classic ? ClassicMetrics.standard.contentInset : 12
        view.addSubview(scroll)
        NSLayoutConstraint.activate([
            scroll.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: pad),
            scroll.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -pad),
            scroll.topAnchor.constraint(equalTo: view.topAnchor, constant: pad),
            scroll.bottomAnchor.constraint(equalTo: view.bottomAnchor, constant: -pad),
        ])
        if appearance == .classic {
            ClassicLayout.paintWindowBackground(view)
        }
    }

    private func render() {
        textView.string = log
        if appearance == .classic {
            textView.font = NSFont(name: "Monaco", size: 10) ?? ClassicTypography.standard.small
            textView.textColor = ClassicColors.standard.bodyText
        } else {
            textView.font = NSFont.monospacedSystemFont(ofSize: 11, weight: .regular)
            textView.textColor = .labelColor
        }
    }

    private static let stamp: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateStyle = .medium
        formatter.timeStyle = .medium
        return formatter
    }()
}
