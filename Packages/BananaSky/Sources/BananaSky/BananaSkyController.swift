import AppKit
import AppPlugins
import ChatCore
import ClassicUI

public final class BananaSkyController: NSViewController, PluginContentControlling {
    static let contentSize = NSSize(width: 520, height: 248)

    private var appearance: Appearance
    private let defaults: PluginDefaults
    private let client: SkyClient

    private var zipField: NSTextField?
    private var forecastButton: NSButton?
    private var artView: NSImageView?
    private var headline: NSTextField?
    private var details: NSTextField?
    private var daysStack: NSStackView?
    private static let refreshInterval: TimeInterval = 60 * 60
    private static let fetchedAtKey = "forecastFetchedAt"

    private var task: Task<Void, Never>?
    private var refreshTimer: Timer?
    private var lastForecast: SkyForecast?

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
        refreshTimer?.invalidate()
    }

    public override func viewDidAppear() {
        super.viewDidAppear()
        startHourlyRefresh()
        refreshIfStale()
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

        let headline = makeLabel("Enter a US zip code.", classic: classic, size: classic ? 12 : 13, lines: 2)
        self.headline = headline

        let details = makeLabel("", classic: classic, size: classic ? 10 : 11, lines: 3)
        self.details = details

        let days = NSStackView()
        days.orientation = .horizontal
        days.alignment = .top
        days.distribution = .fillEqually
        days.spacing = 4
        days.translatesAutoresizingMaskIntoConstraints = false
        daysStack = days

        view.addSubview(field)
        view.addSubview(button)
        view.addSubview(art)
        view.addSubview(headline)
        view.addSubview(details)
        view.addSubview(days)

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
            art.topAnchor.constraint(equalTo: field.bottomAnchor, constant: 8),
            art.widthAnchor.constraint(equalToConstant: 128),
            art.heightAnchor.constraint(equalToConstant: 96),

            headline.leadingAnchor.constraint(equalTo: art.trailingAnchor, constant: 8),
            headline.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -inset),
            headline.topAnchor.constraint(equalTo: art.topAnchor),

            details.leadingAnchor.constraint(equalTo: headline.leadingAnchor),
            details.trailingAnchor.constraint(equalTo: headline.trailingAnchor),
            details.topAnchor.constraint(equalTo: headline.bottomAnchor, constant: 2),

            days.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: inset),
            days.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -inset),
            days.topAnchor.constraint(equalTo: art.bottomAnchor, constant: 8),
            days.bottomAnchor.constraint(lessThanOrEqualTo: view.bottomAnchor, constant: -inset),
        ])

        if lastForecast == nil, let raw = defaults.string(forKey: "forecast") {
            lastForecast = try? JSONDecoder().decode(SkyForecast.self, from: Data(raw.utf8))
        }
        if let lastForecast {
            show(lastForecast)
        }
    }

    private func makeLabel(_ text: String, classic: Bool, size: CGFloat, lines: Int) -> NSTextField {
        let label = NSTextField(labelWithString: text)
        label.lineBreakMode = .byWordWrapping
        label.maximumNumberOfLines = lines
        label.font = classic ? ClassicTypography.charcoal(ofSize: size) : .systemFont(ofSize: size)
        label.textColor = classic ? ClassicColors.standard.bodyText : .labelColor
        label.translatesAutoresizingMaskIntoConstraints = false
        return label
    }

    @objc private func forecastClicked() {
        let zip = zipField?.stringValue ?? ""
        defaults.set(zip, forKey: "zip")
        beginFetch(zip: zip, quiet: false)
    }

    private func startHourlyRefresh() {
        guard refreshTimer == nil else { return }
        let timer = Timer(timeInterval: Self.refreshInterval, repeats: true) { [weak self] _ in
            self?.refreshCurrentZip()
        }
        timer.tolerance = 60
        RunLoop.main.add(timer, forMode: .common)
        refreshTimer = timer
    }

    private func refreshIfStale() {
        let fetched = defaults.string(forKey: Self.fetchedAtKey).flatMap(Double.init) ?? 0
        guard Date().timeIntervalSince1970 - fetched >= Self.refreshInterval else { return }
        refreshCurrentZip()
    }

    private func refreshCurrentZip() {
        let zip = zipField?.stringValue ?? defaults.string(forKey: "zip") ?? ""
        beginFetch(zip: zip, quiet: true)
    }

    private func beginFetch(zip: String, quiet: Bool) {
        guard zip.filter(\.isNumber).count == 5 else {
            if !quiet { showFailure(.invalidZip) }
            return
        }
        if !quiet {
            forecastButton?.isEnabled = false
            headline?.stringValue = "Looking up \(zip)…"
            details?.stringValue = ""
            clearDays()
        }
        task?.cancel()
        task = Task { [weak self] in
            guard let self else { return }
            do {
                let forecast = try await client.forecast(zip: zip)
                await MainActor.run {
                    self.show(forecast, stamp: true)
                }
            } catch let error as SkyServiceError {
                await MainActor.run {
                    if !quiet { self.showFailure(error) }
                }
            } catch {
                await MainActor.run {
                    if !quiet { self.showFailure(.badResponse) }
                }
            }
        }
    }

    private func show(_ forecast: SkyForecast, stamp: Bool = false) {
        lastForecast = forecast
        if let data = try? JSONEncoder().encode(forecast) {
            defaults.set(String(data: data, encoding: .utf8), forKey: "forecast")
        }
        if stamp {
            defaults.set(String(Date().timeIntervalSince1970), forKey: Self.fetchedAtKey)
        }
        forecastButton?.isEnabled = true
        let now = forecast.now
        let degrees = Int(now.temperatureFahrenheit.rounded())
        headline?.stringValue = "\(forecast.place)  \(degrees)°  \(now.condition.title)"
        details?.stringValue = currentDetails(forecast)
        artView?.image = SkyArt.image(for: now.condition)
        fillDays(forecast)
    }

    private func currentDetails(_ forecast: SkyForecast) -> String {
        let now = forecast.now
        let feels = Int(now.feelsLikeFahrenheit.rounded())
        var lines = [
            "Feels \(feels)°   \(now.isDay ? "Sun" : "Night")   Clouds \(now.cloudCoverPercent)%   Humidity \(now.humidityPercent)%   Wind \(Int(now.windMph.rounded())) mph",
            "Precip \(inches(now.precipitationInches))   Rain \(inches(now.rainInches))   Showers \(inches(now.showersInches))   Snow \(inches(now.snowfallInches))",
        ]
        if let today = forecast.days.first, let sunrise = today.sunrise, let sunset = today.sunset {
            lines.append("Sunrise \(clock(sunrise, forecast.timeZone))   Sunset \(clock(sunset, forecast.timeZone))")
        }
        return lines.joined(separator: "\n")
    }

    private func fillDays(_ forecast: SkyForecast) {
        clearDays()
        let classic = appearance == .classic
        let weekday = DateFormatter()
        weekday.dateFormat = "EEE"
        weekday.timeZone = forecast.timeZone
        for day in forecast.days {
            let column = NSStackView()
            column.orientation = .vertical
            column.alignment = .centerX
            column.spacing = 1
            let art = NSImageView()
            art.imageScaling = .scaleProportionallyUpOrDown
            art.animates = true
            art.image = SkyArt.image(for: day.condition)
            art.translatesAutoresizingMaskIntoConstraints = false
            art.widthAnchor.constraint(equalToConstant: 40).isActive = true
            art.heightAnchor.constraint(equalToConstant: 30).isActive = true
            let high = Int(day.highFahrenheit.rounded())
            let low = Int(day.lowFahrenheit.rounded())
            let chance = day.precipChancePercent.map { "\($0)%" } ?? "—"
            column.addArrangedSubview(art)
            for text in [weekday.string(from: day.date), "\(low)°/\(high)°", inches(day.precipitationInches), chance] {
                let label = makeLabel(text, classic: classic, size: 10, lines: 1)
                label.alignment = .center
                column.addArrangedSubview(label)
            }
            daysStack?.addArrangedSubview(column)
        }
    }

    private func clearDays() {
        daysStack?.arrangedSubviews.forEach {
            daysStack?.removeArrangedSubview($0)
            $0.removeFromSuperview()
        }
    }

    private func inches(_ value: Double) -> String {
        String(format: "%.2f in", value)
    }

    private func clock(_ date: Date, _ timeZone: TimeZone) -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "h:mm a"
        formatter.timeZone = timeZone
        return formatter.string(from: date)
    }

    private func showFailure(_ error: SkyServiceError) {
        lastForecast = nil
        forecastButton?.isEnabled = true
        artView?.image = nil
        details?.stringValue = ""
        clearDays()
        switch error {
        case .invalidZip:
            headline?.stringValue = "Use a 5-digit US zip code."
        case .unknownZip:
            headline?.stringValue = "That zip code was not found."
        case .badResponse:
            headline?.stringValue = "Forecast unavailable."
        }
    }
}
