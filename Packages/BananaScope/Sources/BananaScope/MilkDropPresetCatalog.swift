import Foundation

/// One Cream-of-the-Crop preset entry from the bundled index.
struct MilkDropPresetEntry: Hashable, Sendable {
    let path: String
    let name: String
    let category: String
    let subcategory: String

    var searchText: String {
        "\(name) \(category) \(subcategory) \(path)".lowercased()
    }
}

struct MilkDropKeeperRecord: Hashable, Sendable {
    var path: String
    var name: String
}

/// Bundled CotC index + on-disk cache of downloaded `.milk` files.
enum MilkDropPresetCatalog {
    private static let remoteBase =
        "https://raw.githubusercontent.com/projectM-visualizer/presets-cream-of-the-crop/master/"

    /// Friendly display titles assigned to keepers (editor picks the next unused name).
    static let displayNamePool: [String] = [
        "Concrete Melon Groove Reactor",
        "Pulp Mass Void Delta",
        "Sub-Basement Funk Berry Phase",
        "Monolithic Citrus Transmutation",
        "Tropic Slab Resonance 9000",
        "Structural Mango Frequency Distortion",
        "Funky Aggregate Pulp Shift",
        "Prestressed Guava Wobble Matrix",
        "Bunker Bananarama Modulation",
        "Juice Beam Foundation Layer",
        "Porous Papaya Orbital Pulsar",
        "Raw Cement Velvet Rhythms",
        "Hyper-Density Nectar Vector",
        "Cantilevered Cosmic Fig",
        "Deep Groove Rebar Tangelo",
        "Asphalt Kiwi Super-Spectrum",
        "Interlocking Plum Oscillations",
        "Groove Concrete Passion Drift",
        "Brut Plum Velocity Channel",
        "Mega-Structure Mango Phase Shift",
        "Reinforced Lychee Waveform",
        "Groove-Cast Apricot Monolith",
        "Psychedelic Pumice Starfruit",
        "Sub-Level Coconut Frequency Bounce",
        "Heavy Foundation Passion Pulse",
        "Citrus Matrix Aggregate Flux",
        "Bunker-Grade Berry Funk Continuum",
        "Plaster Persimmon Orbit",
        "Cosmic Slab Melon Interference",
        "Hyper-Pulp Gravel Synapse",
        "Monochrome Guava Funk Chamber",
        "Tropic Concrete Resonator 99",
        "Pulp-Infused Cement Vector",
        "Stippled Starfruit Orbit",
        "Funk-Engineered Foundation Fig",
        "Sub-Aggregate Papaya Wave",
        "Structural Passion Fruit Spectrum",
        "Asphalt Citrus Phase Loop",
        "Raw-Beam Cantaloupe Distortion",
        "Interstellar Cement Cherry Shift",
        "Sub-Slab Groove Dynamics",
        "Porous Melon Monolith Wave",
        "Deep-Foundation Dragonfruit Echo",
        "Heavyweight Funk Nectar Matrix",
        "Prestressed Citrus Resonance",
        "Hyper-Dense Plum Flux",
        "Aggregate Mango Frequency Vault",
        "Psychedelic Rebar Guava",
        "Bunker-Cast Tangelo Phase",
        "Raw Concrete Tropic Continuum",
    ]

    private static let lock = NSLock()
    private static var cachedEntries: [MilkDropPresetEntry]?
    private static var cachedKeeperEntries: [MilkDropPresetEntry]?

    static var cacheDirectory: URL {
        let root = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Banana/MilkDrop/cotc-cache", isDirectory: true)
        try? FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        return root
    }

    static var keepersURL: URL {
        let root = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Banana/MilkDrop", isDirectory: true)
        try? FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        return root.appendingPathComponent("keepers.json", isDirectory: false)
    }

    /// App Support keepers if present; otherwise the shipped curated list (order preserved).
    static func resolvedKeeperRecords() -> [MilkDropKeeperRecord] {
        let disk = loadKeeperRecords(from: keepersURL)
        if !disk.isEmpty { return disk }
        return loadBundledKeeperRecords()
    }

    static func resolvedKeepers() -> [String: String] {
        Dictionary(uniqueKeysWithValues: resolvedKeeperRecords().map { ($0.path, $0.name) })
    }

    static func loadKeepers() -> [String: String] {
        Dictionary(uniqueKeysWithValues: loadKeeperRecords(from: keepersURL).map { ($0.path, $0.name) })
    }

    static func loadKeeperRecords() -> [MilkDropKeeperRecord] {
        loadKeeperRecords(from: keepersURL)
    }

    private static func loadKeeperRecords(from url: URL) -> [MilkDropKeeperRecord] {
        guard let data = try? Data(contentsOf: url),
              let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let items = root["keepers"] as? [[String: Any]]
        else {
            return []
        }
        return items.compactMap { item in
            guard let path = item["path"] as? String else { return nil }
            let name = (item["name"] as? String) ?? path
            return MilkDropKeeperRecord(path: path, name: name)
        }
    }

    private static func loadBundledKeeperRecords() -> [MilkDropKeeperRecord] {
        guard let url = Bundle.module.url(
            forResource: "keepers",
            withExtension: "json",
            subdirectory: "MilkDrop"
        ) else {
            return []
        }
        return loadKeeperRecords(from: url)
    }

    /// Next unused friendly title from the display-name pool.
    static func nextDisplayName(used: Set<String>) -> String {
        for name in displayNamePool where !used.contains(name) {
            return name
        }
        var index = used.count + 1
        while true {
            let candidate = "\(displayNamePool[index % displayNamePool.count]) \(index)"
            if !used.contains(candidate) { return candidate }
            index += 1
        }
    }

    @discardableResult
    static func saveKeepers(_ keepers: [String: String]) throws -> Int {
        // Preserve a stable order: existing resolved order first, then new paths alpha.
        let previousOrder = resolvedKeeperRecords().map(\.path)
        var seen = Set<String>()
        var orderedPaths: [String] = []
        for path in previousOrder where keepers[path] != nil {
            orderedPaths.append(path)
            seen.insert(path)
        }
        for path in keepers.keys.sorted() where !seen.contains(path) {
            orderedPaths.append(path)
        }
        let items = orderedPaths.map { path -> [String: String] in
            ["path": path, "name": keepers[path] ?? path]
        }
        let root: [String: Any] = [
            "version": 2,
            "keepers": items,
            "displayNames": displayNamePool,
        ]
        let data = try JSONSerialization.data(withJSONObject: root, options: [.prettyPrinted, .sortedKeys])
        try data.write(to: keepersURL, options: .atomic)
        lock.lock()
        cachedKeeperEntries = nil
        lock.unlock()
        return items.count
    }

    /// Curated MilkDrop list for normal picking (fast — does not load the CotC index).
    static func keeperEntries() -> [MilkDropPresetEntry] {
        lock.lock()
        if let cachedKeeperEntries {
            lock.unlock()
            return cachedKeeperEntries
        }
        lock.unlock()

        let records = resolvedKeeperRecords()
        let loaded: [MilkDropPresetEntry] = records.map { record in
            let parts = record.path.split(separator: "/").map(String.init)
            return MilkDropPresetEntry(
                path: record.path,
                name: record.name,
                category: parts.count > 1 ? parts[0] : "MilkDrop",
                subcategory: parts.count > 2 ? parts[1] : ""
            )
        }

        lock.lock()
        cachedKeeperEntries = loaded
        lock.unlock()
        return loaded
    }

    /// Full culled CotC index for the editor browser.
    static func allEntries() -> [MilkDropPresetEntry] {
        lock.lock()
        defer { lock.unlock() }
        if let cachedEntries { return cachedEntries }
        let loaded = loadIndex()
        cachedEntries = loaded
        return loaded
    }

    static func categories(from entries: [MilkDropPresetEntry]) -> [String] {
        var seen = Set<String>()
        var ordered: [String] = []
        for entry in entries where !entry.category.isEmpty {
            if seen.insert(entry.category).inserted {
                ordered.append(entry.category)
            }
        }
        return ordered
    }

    static func categories() -> [String] {
        categories(from: allEntries())
    }

    static func filtered(
        query: String,
        category: String?,
        in entries: [MilkDropPresetEntry]? = nil
    ) -> [MilkDropPresetEntry] {
        let source = entries ?? allEntries()
        let needle = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return source.filter { entry in
            if let category, !category.isEmpty, entry.category != category {
                return false
            }
            if needle.isEmpty { return true }
            return entry.searchText.contains(needle)
        }
    }

    static func entry(path: String) -> MilkDropPresetEntry? {
        keeperEntries().first { $0.path == path } ?? allEntries().first { $0.path == path }
    }

    static func localURL(for path: String) -> URL {
        cacheDirectory.appendingPathComponent(path, isDirectory: false)
    }

    /// Returns a local file URL, downloading from CotC if needed.
    static func resolveFile(for path: String) async throws -> URL {
        let local = localURL(for: path)
        if FileManager.default.fileExists(atPath: local.path) {
            return local
        }
        let encoded = path
            .split(separator: "/", omittingEmptySubsequences: false)
            .map { segment -> String in
                String(segment).addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? String(segment)
            }
            .joined(separator: "/")
        guard let remote = URL(string: remoteBase + encoded) else {
            throw CatalogError.badURL(path)
        }
        let (data, response) = try await URLSession.shared.data(from: remote)
        if let http = response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
            throw CatalogError.http(http.statusCode)
        }
        guard !data.isEmpty else { throw CatalogError.emptyFile }
        try FileManager.default.createDirectory(
            at: local.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        try data.write(to: local, options: .atomic)
        return local
    }

    private static func loadIndex() -> [MilkDropPresetEntry] {
        guard let url = Bundle.module.url(
            forResource: "cotc-index",
            withExtension: "json",
            subdirectory: "MilkDrop"
        ),
            let data = try? Data(contentsOf: url),
            let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
            let presets = root["presets"] as? [[String: Any]]
        else {
            NSLog("BananaScope: failed to load MilkDrop/cotc-index.json")
            return []
        }
        return presets.compactMap { dict in
            guard let path = dict["p"] as? String,
                  let name = dict["n"] as? String
            else { return nil }
            return MilkDropPresetEntry(
                path: path,
                name: name,
                category: dict["c"] as? String ?? "",
                subcategory: dict["s"] as? String ?? ""
            )
        }
    }

    enum CatalogError: LocalizedError {
        case badURL(String)
        case http(Int)
        case emptyFile

        var errorDescription: String? {
            switch self {
            case .badURL(let path): return "Bad preset URL for \(path)"
            case .http(let code): return "Download failed (\(code))"
            case .emptyFile: return "Empty preset file"
            }
        }
    }
}
