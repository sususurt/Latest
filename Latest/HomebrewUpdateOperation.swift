import Foundation

struct ManagedCask: Hashable {
    let prefix: URL
    let token: String
    var executable: URL { prefix.appending(path: "bin/brew") }
    var arguments: [String] { ["upgrade", "--cask", "--greedy", token] }

    static func valid(_ token: String) -> Bool {
        token.range(of: #"\A[a-z0-9][a-z0-9@._+-]*\z"#, options: .regularExpression) != nil
    }

    // A matching name (or even an installed token) does not prove ownership.
    // Only trust a versioned Caskroom link pointing at this particular app.
    static func installed(prefixes: [URL] = [URL(filePath: "/opt/homebrew"), URL(filePath: "/usr/local")]) -> [String: ManagedCask] {
        let fm = FileManager.default
        var result: [String: Set<ManagedCask>] = [:]
        func children(_ url: URL) -> [URL] {
            (try? fm.contentsOfDirectory(at: url, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles])) ?? []
        }
        for prefix in prefixes where fm.isExecutableFile(atPath: prefix.appending(path: "bin/brew").path) {
            for folder in children(prefix.appending(path: "Caskroom")) where valid(folder.lastPathComponent) {
                let cask = ManagedCask(prefix: prefix, token: folder.lastPathComponent)
                for version in children(folder) {
                    for link in children(version) where link.pathExtension == "app" {
                        guard (try? fm.destinationOfSymbolicLink(atPath: link.path)) != nil else { continue }
                        let target = link.resolvingSymlinksInPath()
                        guard fm.fileExists(atPath: target.path) else { continue }
                        result[target.path, default: []].insert(cask)
                    }
                }
            }
        }
        return result.compactMapValues { $0.count == 1 ? $0.first : nil }
    }
}


final class HomebrewUpdateOperation: UpdateOperation, @unchecked Sendable {
    private static let worker = DispatchQueue(label: "Latest.brew", qos: .utility)
    private let cask: ManagedCask
    private let process = Process()
    private let launchLock = NSLock()

    init(app: App.Bundle, cask: ManagedCask) {
        self.cask = cask
        super.init(bundleIdentifier: app.bundleIdentifier, appIdentifier: app.identifier)
    }

    override func execute() {
        Self.worker.async { [self] in
            guard !isCancelled else { finish(); return }
            guard ManagedCask.valid(cask.token),
                  ManagedCask.installed()[appIdentifier.resolvingSymlinksInPath().path] == cask,
                  Bundle(url: appIdentifier)?.bundleIdentifier == bundleIdentifier else {
                finish(with: LatestError.updateInfoUnavailable)
                return
            }
            process.executableURL = cask.executable
            process.arguments = cask.arguments
            process.standardInput = FileHandle.nullDevice
            process.standardOutput = FileHandle.nullDevice
            process.standardError = FileHandle.nullDevice
            var environment = ProcessInfo.processInfo.environment
            environment["PATH"] = cask.executable.deletingLastPathComponent().path + ":/usr/bin:/bin:/usr/sbin:/sbin"
            environment["HOMEBREW_NO_AUTO_UPDATE"] = "1"
            // Keep brew itself unchanged, but let it refresh stale cask metadata.
            // Otherwise brew can skip a version Latest found online and still exit 0.
            environment["HOMEBREW_FORCE_API_AUTO_UPDATE"] = "1"
            environment["HOMEBREW_NO_INSTALL_CLEANUP"] = "1"
            environment["HOMEBREW_NO_ENV_HINTS"] = "1"
            environment["SUDO_ASKPASS"] = "/usr/bin/false"
            process.environment = environment
            do {
                try launchLock.withLock {
                    guard !isCancelled else { return }
                    progressState = .installing
                    try process.run()
                }
                guard process.processIdentifier > 0 else { finish(); return }
                process.waitUntilExit()
                if isCancelled || process.terminationStatus == 0 {
                    finish()
                } else {
                    finish(with: NSError(domain: "Latest.Homebrew", code: Int(process.terminationStatus),
                        userInfo: [NSLocalizedDescriptionKey: "Homebrew could not upgrade \(cask.token). Check the cask in Terminal."]))
                }
            } catch { finish(with: error) }
        }
    }

    override func cancel() {
        super.cancel()
        launchLock.withLock { if process.isRunning { process.terminate() } }
    }
}
