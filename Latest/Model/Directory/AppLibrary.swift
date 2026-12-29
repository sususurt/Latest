import Foundation

final class AppLibrary {
    private let queue = DispatchQueue(label: "Latest.directory", qos: .utility)
    private var directories: [AppDirectory] = []
    private let onChange: () -> Void
    private var pending: DispatchWorkItem?
    private lazy var store = AppDirectoryStore { [weak self] in
        self?.queue.async { [weak self] in self?.invalidate() }
    }

    init(onChange: @escaping () -> Void) { self.onChange = onChange }

    private func invalidate() {
        pending?.cancel()
        let item = DispatchWorkItem(block: onChange)
        pending = item
        queue.asyncAfter(deadline: .now() + 0.75, execute: item)
    }

    // Each explicit refresh also finds changes in nested directories.
    func scan(_ completion: @escaping (Set<App.Bundle>) -> Void) {
        queue.async { [self] in
            let roots = Set(self.store.URLs.filter(self.store.isReachable))
            let watchQueue = self.queue
            let changed = { [weak self] in self?.invalidate() }
            self.directories = roots.compactMap { url in
                AppDirectory(url: url, queue: watchQueue) { changed() }
            }
            var bundles = Set<App.Bundle>()
            for root in roots {
                let found = BundleCollector.collectBundles(at: root)
                BundleCollector.recordCount(found.count, for: root)
                bundles.formUnion(found)
            }
            completion(bundles)
        }
    }
}

// Store metadata only. Never persist executable actions, remote HTML or URLs
// from update feeds. A cache hit cannot be used to initiate an update.
struct LaunchCache {
    private struct Row: Codable {
        let url: URL
        let id: String
        let name: String
        let source: String
        let version: String?
        let build: String?
    }

    let url: URL
    static let shared = LaunchCache(url: URL.cachesDirectory
        .appending(path: "com.max-langer.Latest/installed-v1.json"))

    func save(_ apps: [App]) {
        let rows = apps.map { app in
            Row(url: app.fileURL, id: app.bundleIdentifier, name: app.name,
                source: app.source.rawValue, version: app.version.versionNumber, build: app.version.buildNumber)
        }
        do {
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try JSONEncoder().encode(rows).write(to: url, options: .atomic)
        } catch { NSLog("Latest could not save its launch cache") }
    }

    func read() -> [App.Bundle] {
        guard let data = try? Data(contentsOf: url),
              let rows = try? JSONDecoder().decode([Row].self, from: data) else { return [] }
        return rows.compactMap { row in
            guard row.url.isFileURL, row.url.pathExtension == "app",
                  let source = App.Source(rawValue: row.source) else { return nil }
            return App.Bundle(version: Version(versionNumber: row.version, buildNumber: row.build),
                name: row.name, bundleIdentifier: row.id, fileURL: row.url, source: source)
        }
    }
}
