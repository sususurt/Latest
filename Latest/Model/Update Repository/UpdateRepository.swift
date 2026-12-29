//
//  UpdateRepository.swift
//  Latest
//
//  Created by Max Langer on 01.10.23.
//  Copyright © 2023 Max Langer. All rights reserved.
//

import AppKit

/// User defaults key for storing the last cache update date.
private let UpdateDateKey = "UpdateDateKey"

/// A storage that fetches update information from an online source.
///
/// Can be asked for update version information for a given application bundle.
class UpdateRepository {
	
	/// Duration after which the cache will be invalidated. (1 hour in seconds)
	private static let cacheInvalidationDuration: Double = 1 * 60 * 60
	
	/// Queue on which requests will be handled.
	private var queue = DispatchQueue(label: "repositoryQueue")

	// MARK: - Init
	
	let fetchCompletedGroup = DispatchGroup()
	
	private init() {
		fetchCompletedGroup.enter()
		fetchCompletedGroup.notify(queue: .main) { [weak self] in
			self?.finalize()
		}
	}
	
	/// Returns a new repository with up to date update information.
	static func newRepository() -> UpdateRepository {
		let repository = UpdateRepository()
		repository.load()
		repository.fetchCompletedGroup.leave()
		
		return repository
	}
	
	
	// MARK: - Accessors
	
	/// Ownership is fixed for the duration of a scan and rechecked before installing.
    private let managed = ManagedCask.installed()

    func cask(for bundle: App.Bundle) -> ManagedCask? {
        managed[bundle.fileURL.resolvingSymlinksInPath().path]
    }

    func updateInfo(for bundle: App.Bundle, handler: @escaping (Entry?, ManagedCask?) -> Void) {
        queue.async {
            let check = {
                let owner = self.cask(for: bundle)
                let entry = self.unsupportedBundleIdentifiers.contains(bundle.bundleIdentifier)
                    ? nil : self.index.match(bundle, managed: owner)
                handler(entry, owner)
            }
            if self.pendingRequests != nil { self.pendingRequests?.append(check) }
            else { check() }
        }
    }

    struct Index {
        private var byID = [String: [Entry]]()
        private var byName = [String: [Entry]]()
        private var byToken = [String: Entry]()

        init(_ entries: [Entry]) {
            for entry in entries where !entry.names.isEmpty {
                byToken[entry.token] = entry
                for id in Set(entry.bundleIdentifiers.map { $0.lowercased() }) {
                    byID[id, default: []].append(entry)
                }
                for name in Set(entry.names.map { $0.lowercased() }) {
                    byName[name, default: []].append(entry)
                }
            }
        }

        func match(_ app: App.Bundle, managed: ManagedCask? = nil) -> Entry? {
            if let managed { return byToken[managed.token] }
            let name = app.fileURL.lastPathComponent.lowercased()
            let matches = byID[app.bundleIdentifier.lowercased()] ?? []
            if matches.count == 1 { return matches.first }
            if matches.count > 1 {
                let exact = matches.filter { $0.names.contains { $0.lowercased() == name } }
                return exact.count == 1 ? exact.first : nil
            }
            guard let candidates = byName[name], candidates.count == 1, let entry = candidates.first else { return nil }
            // A generic filename cannot override a conflicting publisher's IDs.
            let vendor = app.bundleIdentifier.lowercased().split(separator: ".").prefix(2)
            let related = entry.bundleIdentifiers.contains { $0.lowercased().split(separator: ".").prefix(2) == vendor }
            let tokenMatches = entry.token.lowercased() + ".app" == name
            return entry.bundleIdentifiers.isEmpty || related || tokenMatches ? entry : nil
        }
    }

    private var index = Index([])
    private var pendingRequests: [() -> Void]? = []
    private var unsupportedBundleIdentifiers = Set<String>()

	private func finalize() {
		queue.async { [weak self] in
			guard let self else { return }
			guard let pendingRequests else {
				fatalError("Finalize must only be called once!")
			}
			
			// Perform any pending requests
			pendingRequests.forEach { request in
				request()
			}
			
			// Mark repository as loaded.
			self.pendingRequests = nil
		}
	}
	
	/// Load the catalog and exclusion list before answering requests.
	private func load() {
		RemoteURL.allCases.forEach { urlType in
			self.fetchCompletedGroup.enter()
			
			func handle(_ data: Data) {
				switch urlType {
				case .repository:
					parse(data)
				case .unsupportedApps:
					loadUnsupportedApps(from: data)
				}
				
				self.fetchCompletedGroup.leave()
			}
			
			// Check for valid cache file
			let timeInterval = UserDefaults.standard.double(forKey: urlType.userDefaultsKey) as TimeInterval
			if timeInterval > 0, timeInterval.distance(to: Date.timeIntervalSinceReferenceDate) < Self.cacheInvalidationDuration,
			   let cacheURL = urlType.cacheURL, let data = try? Data(contentsOf: cacheURL)  {
				handle(data)
				return
			}
			
			// Fetch data from server
			let session = URLSession(configuration: .default)
			let task = session.dataTask(with: urlType.url) { [weak self] data, response, error in
				guard let self else { return }
				guard let data = data ?? urlType.fallbackData else {
					self.fetchCompletedGroup.leave()
					return
				}
				
				handle(data)
				
				// Store in cache
				if let cacheURL = urlType.cacheURL {
					try? data.write(to: cacheURL)
					UserDefaults.standard.setValue(Date.timeIntervalSinceReferenceDate, forKey: urlType.userDefaultsKey)
				}
			}
			task.resume()

		}
	}
	
	/// Parses the given repository data and finishes loading.
	private func parse(_ repositoryData: Data) {
		do {
			let entries = try JSONDecoder().decode([FailableDecodable<Entry>].self, from: repositoryData).compactMap(\.base)
		
			// Filter out any entries without application name
			self.index = Index(entries)
		} catch {
			self.index = Index([])
		}
	}
	
	private func loadUnsupportedApps(from data: Data) {
		guard let propertyList = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String] else { return }
		unsupportedBundleIdentifiers = Set(propertyList)
	}

	
	// MARK: - Repository URL
	
	private enum RemoteURL: String, CaseIterable {
		
		/// The URL update information is being fetched from.
		case repository = "RepositoryCache"
		
		/// Duration after which the cache will be invalidated. (1 hour in seconds)
		case unsupportedApps = "UnsupportedApps"
		
		/// The actual remote URL the information can be fetched from.
		var url: URL {
			let urlString = switch self {
			case .repository:
				"https://formulae.brew.sh/api/cask.json"
			case .unsupportedApps:
				"https://raw.githubusercontent.com/mangerlahn/Latest/main/Latest/Resources/ExcludedAppIdentifiers.plist"
			}
			
			return URL(string: urlString)!
		}
		
		/// The URL where the cached data will be stored.
		var cacheURL: URL? {
			let name = rawValue
			let pathExtension = switch self {
			case .repository:
				"json"
			case .unsupportedApps:
				"plist"
			}
			
			return FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first?
				.appendingPathComponent(Bundle.main.bundleIdentifier!)
				.appendingPathComponent(name).appendingPathExtension(pathExtension)
		}
		
		/// Possible fallback data within the binary if the remote content could not be fetched.
		var fallbackData: Data? {
			switch self {
			case .repository:
				return nil
			case .unsupportedApps:
				return try! Data(contentsOf: Bundle.main.url(forResource: "ExcludedAppIdentifiers", withExtension: "plist")!)
			}
		}
		
		/// The user defaults key used for storing the cache access information.
		var userDefaultsKey: String {
			rawValue + UpdateDateKey
		}
		
	}

}
