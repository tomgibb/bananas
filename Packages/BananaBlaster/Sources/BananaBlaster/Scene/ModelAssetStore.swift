import Foundation

/// Manages on-demand download and local caching of Banana Blaster's 3D models.
///
/// The `.usdz` models (~318 MB raw) live outside the app bundle so `Bananas.zip`
/// and Sparkle updates stay small (~28 MB). On first launch of Banana Blaster,
/// the pack is downloaded once from `tomgibb/bananas-releases`, extracted into
/// `~/Library/Application Support/Bananas/BananaBlaster/Models/`, and reused on
/// every subsequent open.
final class ModelAssetStore: NSObject, URLSessionDownloadDelegate {
    enum State: Equatable {
        case idle
        case downloading(fraction: Double?, bytesReceived: Int64, bytesExpected: Int64)
        case extracting
        case ready
        case failed(String)
    }

    static let shared = ModelAssetStore()

    /// Bump this and publish a matching GitHub release tag whenever the model pack changes.
    static let packVersion = "v1"
    static let releaseTag = "bananablaster-models-\(packVersion)"
    static let archiveName = "BananaBlasterModels.zip"
    static let downloadURL = URL(
        string: "https://github.com/tomgibb/bananas-releases/releases/download/\(releaseTag)/\(archiveName)"
    )!

    private static let versionMarkerName = ".model-pack-version"

    /// Core models that must exist for an installation to be considered complete.
    private static let requiredSentinelPaths = [
        "TankModel/bananaBlaster.usdz",
        "EnemyModels/apple.usdz",
        "Pickups/pill.usdz",
        "OnFoot/spaceman.usdz",
        "Projectiles/banana_shot.usdz",
    ]

    /// `~/Library/Application Support/Bananas/BananaBlaster/`
    static var baseDirectory: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSTemporaryDirectory())
        return base
            .appendingPathComponent("Bananas", isDirectory: true)
            .appendingPathComponent("BananaBlaster", isDirectory: true)
    }

    /// `~/Library/Application Support/Bananas/BananaBlaster/Models/`
    static var modelsDirectory: URL {
        baseDirectory.appendingPathComponent("Models", isDirectory: true)
    }

    /// Optional developer override (`BANANABLASTER_MODELS_DIR=/path/to/ModelPack`).
    private static var overrideDirectory: URL? {
        guard let raw = ProcessInfo.processInfo.environment["BANANABLASTER_MODELS_DIR"],
              !raw.isEmpty
        else { return nil }
        let url = URL(fileURLWithPath: (raw as NSString).expandingTildeInPath, isDirectory: true)
        var isDir: ObjCBool = false
        guard FileManager.default.fileExists(atPath: url.path, isDirectory: &isDir), isDir.boolValue else {
            return nil
        }
        return url
    }

    private static var activeModelsDirectory: URL {
        overrideDirectory ?? modelsDirectory
    }

    /// Removes the cached pack so the next open downloads it again.
    static func discardInstalledCopy() {
        let fm = FileManager.default
        if fm.fileExists(atPath: modelsDirectory.path) {
            try? fm.removeItem(at: modelsDirectory)
        }
    }

    /// True when the current version of the 3D model pack is already on disk.
    static var isInstalled: Bool {
        if let override = overrideDirectory {
            return hasAllSentinels(in: override)
        }
        let dir = modelsDirectory
        let markerURL = dir.appendingPathComponent(versionMarkerName)
        guard let raw = try? String(contentsOf: markerURL, encoding: .utf8),
              raw.trimmingCharacters(in: .whitespacesAndNewlines) == packVersion
        else { return false }
        return hasAllSentinels(in: dir)
    }

    /// Resolve a model or resource URL: downloaded model store first, then `Bundle.module`.
    static func url(
        forResource name: String,
        withExtension ext: String,
        subdirectory: String? = nil
    ) -> URL? {
        let fm = FileManager.default
        let root = activeModelsDirectory

        if let subdirectory, !subdirectory.isEmpty {
            let nested = root
                .appendingPathComponent(subdirectory, isDirectory: true)
                .appendingPathComponent("\(name).\(ext)")
            if fm.fileExists(atPath: nested.path) {
                return nested
            }
        }
        let flat = root.appendingPathComponent("\(name).\(ext)")
        if fm.fileExists(atPath: flat.path) {
            return flat
        }

        if let subdirectory, !subdirectory.isEmpty,
           let bundled = Bundle.module.url(forResource: name, withExtension: ext, subdirectory: subdirectory)
        {
            return bundled
        }
        return Bundle.module.url(forResource: name, withExtension: ext)
    }

    private static func hasAllSentinels(in directory: URL) -> Bool {
        let fm = FileManager.default
        for rel in requiredSentinelPaths {
            let path = directory.appendingPathComponent(rel).path
            if !fm.fileExists(atPath: path) {
                return false
            }
        }
        return true
    }

    // MARK: - Downloader state (accessed on main queue)

    private(set) var state: State = .idle
    private var observers: [UUID: (State) -> Void] = [:]
    private var session: URLSession?
    private var activeTask: URLSessionDownloadTask?
    private var activeGeneration: Int = 0
    private var lastProgressNotify: CFAbsoluteTime = 0

    private override init() {
        super.init()
    }

    @discardableResult
    func addObserver(_ handler: @escaping (State) -> Void) -> UUID {
        let id = UUID()
        onMain {
            self.observers[id] = handler
            handler(self.state)
        }
        return id
    }

    func removeObserver(_ id: UUID) {
        onMain {
            self.observers.removeValue(forKey: id)
            if self.observers.isEmpty, case .downloading = self.state {
                self.cancelActiveDownloadLocked()
            }
        }
    }

    func ensureInstalled() {
        onMain {
            if Self.isInstalled {
                self.setStateLocked(.ready)
                return
            }
            switch self.state {
            case .downloading, .extracting:
                return
            case .idle, .failed, .ready:
                self.beginDownloadLocked()
            }
        }
    }

    func retryDownload() {
        onMain {
            if Self.isInstalled {
                self.setStateLocked(.ready)
                return
            }
            self.cancelActiveDownloadLocked()
            self.beginDownloadLocked()
        }
    }

    // MARK: - Private main-queue helpers

    private func beginDownloadLocked() {
        activeGeneration += 1
        lastProgressNotify = 0
        setStateLocked(.downloading(fraction: nil, bytesReceived: 0, bytesExpected: -1))

        if session == nil {
            let config = URLSessionConfiguration.default
            config.waitsForConnectivity = false
            config.requestCachePolicy = .reloadIgnoringLocalCacheData
            config.timeoutIntervalForRequest = 30
            config.timeoutIntervalForResource = 60 * 30
            session = URLSession(configuration: config, delegate: self, delegateQueue: nil)
        }

        let task = session!.downloadTask(with: Self.downloadURL)
        activeTask = task
        NSLog("BananaBlaster: starting model pack download from %@", Self.downloadURL.absoluteString)
        task.resume()
    }

    private func cancelActiveDownloadLocked() {
        activeGeneration += 1
        activeTask?.cancel()
        activeTask = nil
        if case .downloading = state {
            setStateLocked(.idle)
        }
    }

    private func setStateLocked(_ next: State) {
        state = next
        let currentObservers = Array(observers.values)
        for handler in currentObservers {
            handler(next)
        }
    }

    private func onMain(_ block: @escaping () -> Void) {
        if Thread.isMainThread {
            block()
        } else {
            DispatchQueue.main.async(execute: block)
        }
    }

    // MARK: - URLSessionDownloadDelegate

    func urlSession(
        _ session: URLSession,
        downloadTask: URLSessionDownloadTask,
        didWriteData bytesWritten: Int64,
        totalBytesWritten: Int64,
        totalBytesExpectedToWrite: Int64
    ) {
        let now = CFAbsoluteTimeGetCurrent()
        onMain {
            guard downloadTask === self.activeTask else { return }
            let fraction: Double? = totalBytesExpectedToWrite > 0
                ? max(0, min(1, Double(totalBytesWritten) / Double(totalBytesExpectedToWrite)))
                : nil
            if now - self.lastProgressNotify < 0.08,
               totalBytesWritten < totalBytesExpectedToWrite
            {
                return
            }
            self.lastProgressNotify = now
            self.setStateLocked(.downloading(
                fraction: fraction,
                bytesReceived: totalBytesWritten,
                bytesExpected: totalBytesExpectedToWrite
            ))
        }
    }

    func urlSession(
        _ session: URLSession,
        downloadTask: URLSessionDownloadTask,
        didFinishDownloadingTo location: URL
    ) {
        if let http = downloadTask.response as? HTTPURLResponse,
           !(200..<300).contains(http.statusCode)
        {
            let status = http.statusCode
            onMain {
                guard downloadTask === self.activeTask else { return }
                self.activeTask = nil
                self.setStateLocked(.failed("Server returned HTTP \(status). Check your connection and retry."))
            }
            return
        }

        // Move the temp file synchronously before URLSession deletes `location`.
        let fm = FileManager.default
        let baseDir = Self.baseDirectory
        let zipCopy = baseDir.appendingPathComponent(".download-\(UUID().uuidString).zip")
        do {
            try fm.createDirectory(at: baseDir, withIntermediateDirectories: true)
            if fm.fileExists(atPath: zipCopy.path) {
                try fm.removeItem(at: zipCopy)
            }
            try fm.moveItem(at: location, to: zipCopy)
        } catch {
            onMain {
                guard downloadTask === self.activeTask else { return }
                self.activeTask = nil
                self.setStateLocked(.failed("Couldn't save download: \(error.localizedDescription)"))
            }
            return
        }

        onMain {
            guard downloadTask === self.activeTask else {
                try? FileManager.default.removeItem(at: zipCopy)
                return
            }
            let generation = self.activeGeneration
            self.activeTask = nil
            self.setStateLocked(.extracting)

            DispatchQueue.global(qos: .userInitiated).async {
                let result = Self.installArchive(at: zipCopy)
                self.onMain {
                    guard generation == self.activeGeneration else { return }
                    switch result {
                    case .success:
                        NSLog("BananaBlaster: model pack %@ installed at %@", Self.packVersion, Self.modelsDirectory.path)
                        self.setStateLocked(.ready)
                    case .failure(let error):
                        NSLog("BananaBlaster: model pack install failed: %@", error.localizedDescription)
                        self.setStateLocked(.failed(error.localizedDescription))
                    }
                }
            }
        }
    }

    func urlSession(
        _ session: URLSession,
        task: URLSessionTask,
        didCompleteWithError error: Error?
    ) {
        guard let error else { return }
        let nsError = error as NSError
        if nsError.domain == NSURLErrorDomain, nsError.code == NSURLErrorCancelled {
            return
        }
        onMain {
            guard task === self.activeTask else { return }
            self.activeTask = nil
            self.setStateLocked(.failed(error.localizedDescription))
        }
    }

    // MARK: - Extraction & atomic install

    private struct InstallError: LocalizedError {
        let message: String
        var errorDescription: String? { message }
    }

    private static func installArchive(at zipURL: URL) -> Result<Void, Error> {
        let fm = FileManager.default
        let stagingDir = baseDirectory.appendingPathComponent(".staging-\(UUID().uuidString)", isDirectory: true)

        defer {
            try? fm.removeItem(at: zipURL)
            try? fm.removeItem(at: stagingDir)
        }

        do {
            try fm.createDirectory(at: stagingDir, withIntermediateDirectories: true)

            let process = Process()
            process.executableURL = URL(fileURLWithPath: "/usr/bin/ditto")
            process.arguments = ["-xk", zipURL.path, stagingDir.path]
            let stderrPipe = Pipe()
            process.standardError = stderrPipe
            try process.run()
            process.waitUntilExit()

            guard process.terminationStatus == 0 else {
                let errData = stderrPipe.fileHandleForReading.readDataToEndOfFile()
                let errText = String(data: errData, encoding: .utf8)?
                    .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
                let detail = errText.isEmpty ? "exit \(process.terminationStatus)" : errText
                return .failure(InstallError(message: "Failed to unpack models (\(detail))."))
            }

            guard let payloadRoot = locatePayloadRoot(in: stagingDir) else {
                return .failure(InstallError(message: "Downloaded model archive is incomplete or unrecognized."))
            }

            let markerURL = payloadRoot.appendingPathComponent(versionMarkerName)
            try "\(packVersion)\n".write(to: markerURL, atomically: true, encoding: .utf8)

            let dest = modelsDirectory
            if fm.fileExists(atPath: dest.path) {
                _ = try fm.replaceItemAt(dest, withItemAt: payloadRoot)
            } else {
                try fm.moveItem(at: payloadRoot, to: dest)
            }
            return .success(())
        } catch {
            return .failure(error)
        }
    }

    /// Supports archives whose files sit either at zip root or inside one enclosing folder.
    private static func locatePayloadRoot(in stagingDir: URL) -> URL? {
        if hasAllSentinels(in: stagingDir) {
            return stagingDir
        }
        let fm = FileManager.default
        guard let children = try? fm.contentsOfDirectory(
            at: stagingDir,
            includingPropertiesForKeys: [.isDirectoryKey],
            options: [.skipsHiddenFiles]
        ) else { return nil }

        for child in children where child.lastPathComponent != "__MACOSX" {
            let isDir = (try? child.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true
            if isDir, hasAllSentinels(in: child) {
                return child
            }
        }
        return nil
    }
}
