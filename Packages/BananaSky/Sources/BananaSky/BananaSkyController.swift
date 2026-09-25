import AppKit
import AppPlugins
import ChatCore
import ClassicUI

public final class BananaSkyController: NSViewController, PluginContentControlling {
    static let contentSize = NSSize(width: 280, height: 320)

    private var appearance: Appearance
    private let defaults: PluginDefaults
    private let client: SkyClient

    private var zipField: NSTextField?
    private var forecastButton: NSButton?
    private var artView: NSImageView?
    private var caption: NSTextField?
    private var task: Task<Void, Never>?

    public init(appearance: Appearance, defaults: PluginDefaults, client: SkyClient = SkyClient()) {
        self.appearance = appearance
        self.defaults = defaults
        self.client = client
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    deinit {
        task?.cancel()
    }

    public override func loadView() {
        view = NSView(frame: NSRect(origin: .zero, size: Self.contentSize))
    }

    public override func viewDidLoad() {
        super.viewDidLoad()
        rebuild()
    }

    public func applyAppearance(_ appearance: Appearance) {
        let zip = zipField?.stringValue
        self.appearance = appearance
        rebuild()
        if let zip, !zip.isEmpty {
            zipField?.stringValue = zip
        }
    }

    private func rebuild() {
        task?.cancel()
        view.subviews.forEach { $0.removeFromSuperview() }

        let classic = appearance == .classic
        if classic {
            ClassicLayout.paintWindowBackground(view)
        } else {
            view.wantsLayer = true
            view.layer?.backgroundColor = NSColor.windowBackgroundColor.cgColor
        }

        let field: NSTextField
        if classic {
            let classicField = ClassicTextField(placeholder: "Zip")
            classicField.stringValue = defaults.string(forKey: "zip") ?? ""
            field = classicField
        } else {
            let modern = NSTextField(string: defaults.string(forKey: "zip") ?? "")
            modern.placeholderString = "Zip"
            modern.font = .systemFont(ofSize: 13)
            modern.translatesAutoresizingMaskIntoConstraints = false
            field = modern
        }
        field.target = self
        field.action = #selector(forecastClicked)
        zipField = field

        let button: NSButton
        if classic {
            button = ClassicButton(title: "Forecast", keyEquivalent: "\r")
        } else {
            let modern = NSButton(title: "Forecast", target: self, action: #selector(forecastClicked))
            modern.keyEquivalent = "\r"
            modern.bezelStyle = .rounded
            modern.translatesAutoresizingMaskIntoConstraints = false
            button = modern
        }
        button.target = self
        button.action = #selector(forecastClicked)
        forecastButton = button

        let art = NSImageView()
        art.imageScaling = .scaleProportionallyUpOrDown
        art.imageAlignment = .alignCenter
        art.animates = true
        art.translatesAutoresizingMaskIntoConstraints = false
        artView = art

        let caption = NSTextField(labelWithString: "Enter a US zip code.")
        caption.alignment = .center
        caption.lineBreakMode = .byWordWrapping
        caption.maximumNumberOfLines = 2
        caption.font = classic ? ClassicTypography.standard.small : .systemFont(ofSize: 12)
        caption.textColor = classic ? ClassicColors.standard.bodyText : .labelColor
        caption.translatesAutoresizingMaskIntoConstraints = false
        self.caption = caption

        view.addSubview(field)
        view.addSubview(button)
        view.addSubview(art)
        view.addSubview(caption)

        let inset: CGFloat = classic ? 8 : 12
        NSLayoutConstraint.activate([
            field.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: inset),
            field.topAnchor.constraint(equalTo: view.topAnchor, constant: inset),
            field.heightAnchor.constraint(equalToConstant: classic ? 22 : 24),

            button.leadingAnchor.constraint(equalTo: field.trailingAnchor, constant: 6),
            button.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -inset),
            button.centerYAnchor.constraint(equalTo: field.centerYAnchor),
            button.widthAnchor.constraint(equalToConstant: 88),

            art.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: inset),
            art.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -inset),
            art.topAnchor.constraint(equalTo: field.bottomAnchor, constant: 8),

            caption.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: inset),
            caption.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -inset),
            caption.topAnchor.constraint(equalTo: art.bottomAnchor, constant: 6),
            caption.bottomAnchor.constraint(equalTo: view.bottomAnchor, constant: -inset),
            caption.heightAnchor.constraint(greaterThanOrEqualToConstant: 32),
        ])
    }

    @objc private func forecastClicked() {
        let zip = zipField?.stringValue ?? ""
        defaults.set(zip, forKey: "zip")
        forecastButton?.isEnabled = false
        caption?.stringValue = "Looking up \(zip)…"
        task?.cancel()
        task = Task { [weak self] in
            guard let self else { return }
            do {
                let forecast = try await client.forecast(zip: zip)
                await MainActor.run {
                    self.show(forecast)
                }
            } catch let error as SkyServiceError {
                await MainActor.run {
                    self.showFailure(error)
                }
            } catch {
                await MainActor.run {
                    self.showFailure(.badResponse)
                }
            }
        }
    }

    private func show(_ forecast: SkyForecast) {
        forecastButton?.isEnabled = true
        let degrees = Int(forecast.temperatureFahrenheit.rounded())
        caption?.stringValue = "\(forecast.place)  \(degrees)°  \(forecast.condition.title)"
        if let image = SkyArt.image(for: forecast.condition) {
            artView?.image = image
        } else {
            artView?.image = nil
        }
    }

    private func showFailure(_ error: SkyServiceError) {
        forecastButton?.isEnabled = true
        artView?.image = nil
        switch error {
        case .invalidZip:
            caption?.stringValue = "Use a 5-digit US zip code."
        case .unknownZip:
            caption?.stringValue = "That zip code was not found."
        case .badResponse:
            caption?.stringValue = "Forecast unavailable."
        }
    }
}
