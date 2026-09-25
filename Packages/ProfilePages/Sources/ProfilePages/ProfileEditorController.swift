import AppKit
import AppPlugins
import ChatCore
import ClassicUI

/// BananaPublic layout from Figma node `2502:54444` (window-relative Y minus 19pt title bar).
private enum BananaPublicLayout {
    // MARK: Type (tweak here)

    /// Form titles (Display Name, Mood, Location, Bio, Link URL 1/2, Picture, Top Friends).
    static let titleSize: CGFloat = 13
    static let titleTracking: CGFloat = 0.25
    /// Single-line fields (Display Name, Mood, Location).
    static let inputSize: CGFloat = 13
    static let inputTracking: CGFloat = 0.25
    /// Link Name / URL fields (Geneva).
    static let linkInputSize: CGFloat = 20
    static let linkInputTracking: CGFloat = 0
    /// Bio multiline.
    static let bioSize: CGFloat = 22
    /// “Select up to N Friends” hint.
    static let hintSize: CGFloat = 17
    static let hintTracking: CGFloat = 0

    // MARK: Spacing (tweak here)

    /// Vertical gap between form rows, top inset, and space under buttons.
    static let spacing: CGFloat = 16
    /// Leading inset for the form column.
    static let formLeading: CGFloat = 20
    /// Gap under a title, above its field.
    static let titleToInput: CGFloat = 8
    /// Gap between Name and URL on a link row.
    static let linkFieldGap: CGFloat = 8
    /// Gap between Save and Cancel.
    static let buttonGap: CGFloat = 4
    /// Extra space above the Save / Cancel row.
    static let beforeButtons: CGFloat = 28

    // MARK: Layout

    /// Form column width beside preview grey.
    static let formPaneWidth: CGFloat = 299
    /// Text field / bio width.
    static let fieldWidth: CGFloat = 253
    /// Single-line field height (kit).
    static let fieldHeight: CGFloat = ClassicMetrics.standard.fittedFieldHeight
    /// Bio well height.
    static let bioHeight: CGFloat = 38
    /// Picture thumb.
    static let pictureSize: CGFloat = 40
}

/// BananaPublic — edit / preview / save own profile.
public final class ProfileEditorController: NSViewController, PluginContentControlling {
    public var onSave: ((UserProfile, DisplayName, Data?) -> Void)?
    public var onCancel: (() -> Void)?
    public var onChoosePicture: (() -> Void)?
    public var onOpenSource: (() -> Void)?
    public var avatarProvider: ((Username) -> Data?)?

    private var appearance: Appearance
    private var roster: [Buddy]
    private var profile: UserProfile
    private var displayNameValue: String
    private var avatarJPEG: Data?
    private var username: Username

    private var displayNameField: NSTextField?
    private var aboutField: ClassicMultilineField?
    private var moodField: NSTextField?
    private var locationField: NSTextField?
    private var link1NameField: NSTextField?
    private var link1URLField: NSTextField?
    private var link2NameField: NSTextField?
    private var link2URLField: NSTextField?
    private var friendsPopNative: NSPopUpButton?
    private var friendsPopClassic: ClassicPopupButton?
    private var pictureThumb: NSImageView?
    private var friendChoices: [Username] = []
    private var selectedTop: [Username] = []
    private var preview: ProfileWebViewController?
    private var statusLabel: NSTextField?
    private weak var saveButton: ClassicButton?
    private var didClearInitialFocus = false

    private static let clearFriendsTag = -10
    /// Busy status beside Cancel (classic Mac green).
    private static let savingTextColor = ClassicColors.rgb(0, 128, 0)

    public init(
        appearance: Appearance,
        username: Username,
        displayName: DisplayName,
        profile: UserProfile,
        roster: [Buddy],
        avatarJPEG: Data?
    ) {
        self.appearance = appearance
        self.username = username
        self.displayNameValue = displayName.rawValue
        self.profile = profile
        self.roster = roster
        self.avatarJPEG = avatarJPEG
        self.selectedTop = Array(profile.topFriends.prefix(UserProfile.topFriendsMaxCount))
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    deinit {
        NotificationCenter.default.removeObserver(self)
    }

    public override func loadView() {
        view = NSView()
        rebuild()
    }

    public override func viewDidAppear() {
        super.viewDidAppear()
        // AppKit keys the first text field on open; keep the form idle until clicked.
        guard !didClearInitialFocus else { return }
        didClearInitialFocus = true
        DispatchQueue.main.async { [weak self] in
            guard let self, let window = self.view.window else { return }
            window.initialFirstResponder = self.view
            window.makeFirstResponder(self.view)
            window.defaultButtonCell = self.saveButton?.cell as? NSButtonCell
        }
    }

    public func applyAppearance(_ appearance: Appearance) {
        self.appearance = appearance
        rebuild()
    }

    public func setBusy(_ busy: Bool, message: String = "") {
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

    public func setAvatarJPEG(_ data: Data?) {
        avatarJPEG = data
        updatePictureThumb()
        refreshPreview()
    }

    /// Current draft style CSS for the overrides panel.
    public var pageSourceCSS: String { profile.css }

    /// Apply style overrides from the ≡ panel and refresh the preview.
    public func applyStyleOverrides(_ overrides: ProfileStyleOverrides) {
        profile.css = ProfilePageCSS.forPublish(overrides: overrides)
        refreshPreview()
    }

    private func rebuild() {
        NotificationCenter.default.removeObserver(self)

        let savedDisplay = displayNameField?.stringValue ?? displayNameValue
        let savedAbout = aboutField?.string ?? profile.about
        let savedMood = moodField?.stringValue ?? profile.mood
        let savedLocation = locationField?.stringValue ?? profile.location
        let savedLink1URL = link1URLField?.stringValue ?? profile.linkURL
        let savedLink1Name = link1NameField?.stringValue ?? profile.linkName
        let savedLink2URL = link2URLField?.stringValue ?? profile.linkURL2
        let savedLink2Name = link2NameField?.stringValue ?? profile.linkName2
        displayNameValue = savedDisplay
        profile.about = savedAbout
        profile.mood = savedMood
        profile.location = savedLocation
        profile.linkURL = savedLink1URL
        profile.linkName = savedLink1Name
        profile.linkURL2 = savedLink2URL
        profile.linkName2 = savedLink2Name

        view.subviews.forEach { $0.removeFromSuperview() }
        children.forEach { $0.removeFromParent() }
        friendsPopNative = nil
        friendsPopClassic = nil
        pictureThumb = nil
        aboutField = nil
        link1NameField = nil
        link1URLField = nil
        link2NameField = nil
        link2URLField = nil
        saveButton = nil
        friendChoices = []

        // BananaPublic is a Platinum screen — always Classic controls.
        ClassicLayout.paintWindowBackground(view)
        let L = BananaPublicLayout.self

        let displayField = makeSingleLineField(placeholder: "Display Name", value: displayNameValue)
        displayNameField = displayField
        let mood = makeMetaField(placeholder: "Mood", value: profile.mood)
        moodField = mood
        let about = ClassicMultilineField(
            string: profile.about,
            font: ClassicTypography.genevaExact(ofSize: L.bioSize),
            height: L.bioHeight
        )
        aboutField = about
        let location = makeMetaField(placeholder: "Location", value: profile.location)
        locationField = location
        let link1 = makeLinkRow(title: "Link URL 1", name: profile.linkName, url: profile.linkURL)
        link1NameField = link1.nameField
        link1URLField = link1.urlField
        let link2 = makeLinkRow(title: "Link URL 2", name: profile.linkName2, url: profile.linkURL2)
        link2NameField = link2.nameField
        link2URLField = link2.urlField
        let pictureRow = makePictureRow()
        let friendsRow = makeFriendsInline()

        let save = makeButton("Save", action: #selector(save), keyEquivalent: "\r")
        saveButton = save
        let cancel = makeButton("Cancel", action: #selector(cancel), keyEquivalent: "\u{1b}")
        let source = makeSourceButton()

        let status = ClassicLabel("")
        status.textColor = ClassicColors.standard.errorText
        status.isHidden = true
        status.setContentHuggingPriority(.defaultHigh, for: .horizontal)
        status.setContentCompressionResistancePriority(.defaultHigh, for: .horizontal)
        statusLabel = status

        let spacer = NSView()
        spacer.setContentHuggingPriority(.defaultLow, for: .horizontal)
        spacer.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)

        let buttonRow = NSStackView(views: [save, cancel, status, spacer, source])
        buttonRow.orientation = .horizontal
        buttonRow.alignment = .centerY
        buttonRow.spacing = L.buttonGap
        buttonRow.translatesAutoresizingMaskIntoConstraints = false
        buttonRow.widthAnchor.constraint(equalToConstant: L.fieldWidth).isActive = true

        let belowButtons = NSView()
        belowButtons.translatesAutoresizingMaskIntoConstraints = false
        belowButtons.heightAnchor.constraint(equalToConstant: L.spacing).isActive = true
        belowButtons.setContentHuggingPriority(.required, for: .vertical)
        belowButtons.setContentCompressionResistancePriority(.required, for: .vertical)

        let displayBlock = labeled(title: "Display Name", field: displayField)
        let moodBlock = labeled(title: "Mood", field: mood)
        let bioBlock = labeled(title: "Bio", field: about)
        let locationBlock = labeled(title: "Location", field: location)
        let pictureBlock = labeled(title: "Picture", field: pictureRow)

        let rows: [NSView] = [
            displayBlock,
            moodBlock,
            locationBlock,
            bioBlock,
            link1.block,
            link2.block,
            pictureBlock,
            friendsRow,
            buttonRow,
            belowButtons,
        ]

        let formStack = NSStackView(views: rows)
        formStack.orientation = .vertical
        formStack.alignment = .leading
        formStack.spacing = L.spacing
        formStack.translatesAutoresizingMaskIntoConstraints = false
        formStack.setCustomSpacing(L.beforeButtons, after: friendsRow)
        formStack.setCustomSpacing(0, after: buttonRow)

        let formPane = NSView()
        formPane.translatesAutoresizingMaskIntoConstraints = false
        formPane.wantsLayer = true
        formPane.layer?.backgroundColor = ClassicColors.standard.windowBackground.cgColor
        formPane.addSubview(formStack)

        let previewHost = ProfileWebViewController()
        preview = previewHost
        addChild(previewHost)
        previewHost.view.translatesAutoresizingMaskIntoConstraints = false
        previewHost.view.wantsLayer = true
        previewHost.view.layer?.backgroundColor = NSColor(srgbRed: 0xDD / 255, green: 0xDD / 255, blue: 0xDD / 255, alpha: 1).cgColor

        view.addSubview(formPane)
        view.addSubview(previewHost.view)

        NSLayoutConstraint.activate([
            formPane.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            formPane.topAnchor.constraint(equalTo: view.topAnchor),
            formPane.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            formPane.widthAnchor.constraint(equalToConstant: L.formPaneWidth),

            formStack.leadingAnchor.constraint(equalTo: formPane.leadingAnchor, constant: L.formLeading),
            formStack.topAnchor.constraint(equalTo: formPane.topAnchor, constant: L.spacing),
            formStack.bottomAnchor.constraint(lessThanOrEqualTo: formPane.bottomAnchor),
            belowButtons.widthAnchor.constraint(equalToConstant: L.fieldWidth),

            displayField.widthAnchor.constraint(equalToConstant: L.fieldWidth),
            mood.widthAnchor.constraint(equalToConstant: L.fieldWidth),
            about.widthAnchor.constraint(equalToConstant: L.fieldWidth),
            location.widthAnchor.constraint(equalToConstant: L.fieldWidth),
            pictureRow.widthAnchor.constraint(equalToConstant: L.fieldWidth),
            displayBlock.widthAnchor.constraint(equalToConstant: L.fieldWidth),
            moodBlock.widthAnchor.constraint(equalToConstant: L.fieldWidth),
            bioBlock.widthAnchor.constraint(equalToConstant: L.fieldWidth),
            locationBlock.widthAnchor.constraint(equalToConstant: L.fieldWidth),
            pictureBlock.widthAnchor.constraint(equalToConstant: L.fieldWidth),

            previewHost.view.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            previewHost.view.trailingAnchor.constraint(equalTo: formPane.leadingAnchor),
            previewHost.view.topAnchor.constraint(equalTo: view.topAnchor),
            previewHost.view.bottomAnchor.constraint(equalTo: view.bottomAnchor),
        ])

        observeText(about.textView)
        displayField.delegate = self
        mood.delegate = self
        location.delegate = self

        refreshPreview()
        view.window?.defaultButtonCell = saveButton?.cell as? NSButtonCell
    }

    private func labeled(title: String, field: NSView) -> NSView {
        let L = BananaPublicLayout.self
        let caption = styledLabel(
            title,
            font: ClassicTypography.charcoal(ofSize: L.titleSize),
            tracking: L.titleTracking
        )
        let stack = NSStackView(views: [caption, field])
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = L.titleToInput
        stack.translatesAutoresizingMaskIntoConstraints = false
        field.widthAnchor.constraint(equalTo: stack.widthAnchor).isActive = true
        return stack
    }

    private func makeLinkRow(title: String, name: String, url: String) -> (
        block: NSView,
        nameField: NSTextField,
        urlField: NSTextField
    ) {
        let L = BananaPublicLayout.self
        let nameField = makeGenevaField(placeholder: "Name", value: name)
        let urlField = makeGenevaField(placeholder: "URL", value: url)
        let nameWidth = floor((L.fieldWidth - L.linkFieldGap) / 2)
        let urlWidth = L.fieldWidth - L.linkFieldGap - nameWidth
        nameField.widthAnchor.constraint(equalToConstant: nameWidth).isActive = true
        urlField.widthAnchor.constraint(equalToConstant: urlWidth).isActive = true

        let row = NSStackView(views: [nameField, urlField])
        row.orientation = .horizontal
        row.alignment = .centerY
        row.spacing = L.linkFieldGap
        row.translatesAutoresizingMaskIntoConstraints = false

        let block = labeled(title: title, field: row)
        block.widthAnchor.constraint(equalToConstant: L.fieldWidth).isActive = true
        nameField.delegate = self
        urlField.delegate = self
        return (block, nameField, urlField)
    }

    private func publishableProfile(from draft: UserProfile) -> UserProfile? {
        var profile = draft
        let slots: [(pair: UserProfile.LinkPair, index: Int)] = [
            (draft.linkPair, 1),
            (draft.linkPair2, 2),
        ]
        for slot in slots {
            switch slot.pair {
            case .none:
                continue
            case .complete(let url, let label):
                if slot.index == 1 {
                    profile.linkURL = url
                    profile.linkName = label
                } else {
                    profile.linkURL2 = url
                    profile.linkName2 = label
                }
            case .missingName:
                setBusy(false, message: "Enter a name for link \(slot.index).")
                return nil
            case .missingURL:
                setBusy(false, message: "Enter a URL for link \(slot.index).")
                return nil
            case .invalidURL:
                setBusy(false, message: "Enter a valid web address for link \(slot.index).")
                return nil
            }
        }
        return profile
    }

    private func styledLabel(_ text: String, font: NSFont, tracking: CGFloat) -> ClassicLabel {
        let label = ClassicLabel(text)
        var attributes: [NSAttributedString.Key: Any] = [
            .font: font,
            .foregroundColor: ClassicColors.standard.bodyText,
        ]
        if tracking != 0 {
            attributes[.kern] = tracking
        }
        label.attributedStringValue = NSAttributedString(string: text, attributes: attributes)
        return label
    }

    private func observeText(_ text: NSTextView) {
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(textDidChange),
            name: NSText.didChangeNotification,
            object: text
        )
    }

    @objc private func textDidChange(_ note: Notification) {
        refreshPreview()
    }

    @objc private func openSource() {
        onOpenSource?()
    }

    @objc private func choosePicture() {
        onChoosePicture?()
    }

    @objc private func friendsMenuNative(_ sender: NSPopUpButton) {
        guard let item = sender.selectedItem else { return }
        if item.tag == Self.clearFriendsTag {
            selectedTop = []
            sender.selectItem(at: 0)
            rebuild()
            return
        }
        guard let raw = item.representedObject as? String,
              let username = Username(raw) else {
            sender.selectItem(at: 0)
            return
        }
        toggleFriend(username)
        sender.selectItem(at: 0)
        rebuild()
    }

    @objc private func friendsMenuClassic(_ sender: ClassicPopupButton) {
        let tag = sender.selectedTag
        if tag == Self.clearFriendsTag {
            selectedTop = []
            rebuild()
            return
        }
        guard tag > 0, tag <= friendChoices.count else {
            rebuild()
            return
        }
        toggleFriend(friendChoices[tag - 1])
        rebuild()
    }

    private func toggleFriend(_ username: Username) {
        if let index = selectedTop.firstIndex(of: username) {
            selectedTop.remove(at: index)
        } else if selectedTop.count < UserProfile.topFriendsMaxCount {
            selectedTop.append(username)
        }
    }

    @objc private func save() {
        let nameText = displayNameField?.stringValue ?? displayNameValue
        guard let name = DisplayName(nameText) else {
            setBusy(false, message: "Enter a display name.")
            return
        }
        let draft = UserProfile(
            about: aboutField?.string ?? "",
            mood: moodField?.stringValue ?? "",
            location: locationField?.stringValue ?? "",
            linkURL: link1URLField?.stringValue ?? "",
            linkName: link1NameField?.stringValue ?? "",
            linkURL2: link2URLField?.stringValue ?? "",
            linkName2: link2NameField?.stringValue ?? "",
            topFriends: Array(selectedTop.prefix(UserProfile.topFriendsMaxCount)),
            css: self.profile.css,
            bodyHtml: self.profile.bodyHtml
        ).clamped()
        guard let profile = publishableProfile(from: draft) else { return }
        onSave?(profile, name, avatarJPEG)
    }

    @objc private func cancel() {
        onCancel?()
    }

    private func refreshPreview() {
        let nameText = displayNameField?.stringValue ?? displayNameValue
        let display = DisplayName(nameText) ?? DisplayName(username.rawValue) ?? .fallback
        let draft = UserProfile(
            about: aboutField?.string ?? profile.about,
            mood: moodField?.stringValue ?? profile.mood,
            location: locationField?.stringValue ?? profile.location,
            linkURL: link1URLField?.stringValue ?? profile.linkURL,
            linkName: link1NameField?.stringValue ?? profile.linkName,
            linkURL2: link2URLField?.stringValue ?? profile.linkURL2,
            linkName2: link2NameField?.stringValue ?? profile.linkName2,
            topFriends: selectedTop,
            css: profile.css,
            bodyHtml: profile.bodyHtml
        )
        let friends: [ProfileFriendDisplay] = selectedTop.compactMap { user in
            let jpeg = avatarProvider?(user)
            if let buddy = roster.first(where: { $0.username == user }) {
                return ProfileFriendDisplay(
                    username: user,
                    displayName: buddy.displayName,
                    avatarJPEG: jpeg
                )
            }
            return DisplayName(user.rawValue).map {
                ProfileFriendDisplay(username: user, displayName: $0, avatarJPEG: jpeg)
            }
        }
        let html = ProfilePageHTML.render(
            .init(
                username: username,
                displayName: display,
                profile: draft,
                friends: friends,
                avatarJPEG: avatarJPEG,
                canAdd: false,
                canChat: false
            )
        )
        preview?.loadHTML(html)
    }

    private func makePictureRow() -> NSView {
        let thumb = NSImageView()
        thumb.imageScaling = .scaleAxesIndependently
        thumb.wantsLayer = true
        thumb.layer?.borderWidth = 1
        thumb.layer?.borderColor = NSColor(srgbRed: 0x26 / 255, green: 0x26 / 255, blue: 0x26 / 255, alpha: 1).cgColor
        thumb.layer?.backgroundColor = ClassicColors.standard.controlBackground.cgColor
        thumb.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            thumb.widthAnchor.constraint(equalToConstant: BananaPublicLayout.pictureSize),
            thumb.heightAnchor.constraint(equalToConstant: BananaPublicLayout.pictureSize),
        ])
        pictureThumb = thumb
        updatePictureThumb()

        let change = makeButton("Change Picture", action: #selector(choosePicture))
        let row = NSStackView(views: [thumb, change])
        row.orientation = .horizontal
        row.alignment = .centerY
        row.spacing = 18
        row.translatesAutoresizingMaskIntoConstraints = false
        return row
    }

    private func updatePictureThumb() {
        guard let pictureThumb else { return }
        if let avatarJPEG, let image = NSImage(data: avatarJPEG) {
            pictureThumb.image = image
        } else {
            pictureThumb.image = nil
        }
    }

    /// Top Friends label above Select… (full field width) + hint under the menu.
    private func makeFriendsInline() -> NSView {
        let L = BananaPublicLayout.self
        let popup = makeFriendsPopup()
        popup.setContentHuggingPriority(.defaultLow, for: .horizontal)
        popup.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)

        let hint = styledLabel(
            "Select up to \(UserProfile.topFriendsMaxCount) Friends",
            font: ClassicTypography.genevaExact(ofSize: L.hintSize),
            tracking: L.hintTracking
        )

        let menuColumn = NSStackView(views: [popup, hint])
        menuColumn.orientation = .vertical
        menuColumn.alignment = .leading
        menuColumn.spacing = 0
        menuColumn.translatesAutoresizingMaskIntoConstraints = false
        popup.widthAnchor.constraint(equalTo: menuColumn.widthAnchor).isActive = true
        hint.widthAnchor.constraint(equalTo: menuColumn.widthAnchor).isActive = true

        let block = labeled(title: "Top Friends", field: menuColumn)
        block.widthAnchor.constraint(equalToConstant: L.fieldWidth).isActive = true
        return block
    }

    private func makeButton(_ title: String, action: Selector, keyEquivalent: String = "") -> ClassicButton {
        let button = ClassicButton(title: title, keyEquivalent: keyEquivalent)
        button.target = self
        button.action = action
        button.translatesAutoresizingMaskIntoConstraints = false
        return button
    }

    /// <> page-source control: square face, tight padding around the glyph.
    private func makeSourceButton() -> NSButton {
        let button = ClassicButton(title: "<>")
        button.target = self
        button.action = #selector(openSource)
        button.toolTip = "Style overrides…"
        button.translatesAutoresizingMaskIntoConstraints = false
        let side = ClassicMetrics.standard.buttonFaceHeight
        button.widthAnchor.constraint(greaterThanOrEqualToConstant: side).isActive = true
        button.heightAnchor.constraint(equalToConstant: side).isActive = true
        return button
    }

    private func makeSingleLineField(placeholder: String, value: String) -> NSTextField {
        makeCharcoalField(
            placeholder: placeholder,
            value: value,
            size: BananaPublicLayout.inputSize
        )
    }

    /// Mood / Location — Charcoal input, capped at 30 characters.
    private func makeMetaField(placeholder: String, value: String) -> NSTextField {
        makeCharcoalField(
            placeholder: placeholder,
            value: String(value.prefix(UserProfile.moodMaxLength)),
            size: BananaPublicLayout.inputSize
        )
    }

    private func makeCharcoalField(placeholder: String, value: String, size: CGFloat) -> NSTextField {
        makeStyledField(
            placeholder: placeholder,
            value: value,
            font: ClassicTypography.charcoal(ofSize: size),
            tracking: BananaPublicLayout.inputTracking
        )
    }

    private func makeGenevaField(placeholder: String, value: String) -> NSTextField {
        makeStyledField(
            placeholder: placeholder,
            value: value,
            font: ClassicTypography.genevaExact(ofSize: BananaPublicLayout.linkInputSize),
            tracking: BananaPublicLayout.linkInputTracking
        )
    }

    private func makeStyledField(
        placeholder: String,
        value: String,
        font: NSFont,
        tracking: CGFloat
    ) -> NSTextField {
        let field = ClassicTextField(placeholder: placeholder)
        field.font = font
        field.letterSpacing = tracking
        field.stringValue = value
        field.setContentHuggingPriority(.defaultLow, for: .horizontal)
        field.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        for constraint in field.constraints where constraint.firstAttribute == .height {
            constraint.isActive = false
        }
        let line = max(ceil(font.ascender - font.descender), ceil(font.pointSize))
        let height = max(ClassicMetrics.standard.fieldHeight, ClassicMetrics.standard.fieldInset * 2 + line)
        field.heightAnchor.constraint(equalToConstant: height).isActive = true
        return field
    }

    private func makeFriendsPopup() -> NSView {
        friendChoices = roster.map(\.username)
        let faceTitle = "Select…"
        let popup = ClassicPopupButton()
        var items: [ClassicPopupItem] = []
        for (index, username) in friendChoices.enumerated() {
            let buddy = roster.first(where: { $0.username == username })
            let title = buddy?.displayName.rawValue ?? username.rawValue
            let checked = selectedTop.contains(username)
            let enabled = checked || selectedTop.count < UserProfile.topFriendsMaxCount
            items.append(
                ClassicPopupItem(
                    title: title,
                    tag: index + 1,
                    isEnabled: enabled,
                    isChecked: checked
                )
            )
        }
        items.append(.separator())
        items.append(ClassicPopupItem(title: "Clear", tag: Self.clearFriendsTag))
        popup.items = items
        popup.selectedTag = 0
        popup.faceTitle = selectedTop.isEmpty
            ? faceTitle
            : "\(faceTitle) (\(selectedTop.count)/\(UserProfile.topFriendsMaxCount))"
        popup.target = self
        popup.action = #selector(friendsMenuClassic(_:))
        friendsPopClassic = popup
        return popup
    }
}

extension ProfileEditorController: NSTextFieldDelegate {
    private func isLinkNameField(_ control: NSControl) -> Bool {
        control === link1NameField || control === link2NameField
    }

    private func isLinkURLField(_ control: NSControl) -> Bool {
        control === link1URLField || control === link2URLField
    }

    public func controlTextDidChange(_ obj: Notification) {
        if let field = obj.object as? NSTextField {
            if field === moodField || field === locationField {
                let max = UserProfile.moodMaxLength
                if field.stringValue.count > max {
                    field.stringValue = String(field.stringValue.prefix(max))
                }
            } else if isLinkNameField(field) {
                let max = UserProfile.linkNameMaxLength
                if field.stringValue.count > max {
                    field.stringValue = String(field.stringValue.prefix(max))
                }
            } else if isLinkURLField(field) {
                let max = UserProfile.linkURLMaxLength
                if field.stringValue.count > max {
                    field.stringValue = String(field.stringValue.prefix(max))
                }
            }
        }
        refreshPreview()
    }

    public func control(
        _ control: NSControl,
        textView: NSTextView,
        shouldChangeTextIn affectedCharRange: NSRange,
        replacementString: String?
    ) -> Bool {
        let max: Int
        if control === moodField || control === locationField {
            max = UserProfile.moodMaxLength
        } else if isLinkNameField(control) {
            max = UserProfile.linkNameMaxLength
        } else if isLinkURLField(control) {
            max = UserProfile.linkURLMaxLength
        } else {
            return true
        }
        let replacement = replacementString ?? ""
        let current = textView.string as NSString
        let next = current.replacingCharacters(in: affectedCharRange, with: replacement)
        return next.count <= max
    }
}
