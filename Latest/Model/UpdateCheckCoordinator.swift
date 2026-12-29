//
//  UpdateCheckCoordinator.swift
//  Latest
//
//  Created by Max Langer on 07.04.17.
//  Copyright © 2017 Max Langer. All rights reserved.
//

import Foundation

/**
 Protocol that defines some methods on reporting the progress of the update checking process.
 */
protocol UpdateCheckProgressReporting : AnyObject {
    
	/// Indicates that the scan process has been started.
	func updateCheckerDidStartScanningForApps(_ updateChecker: UpdateCheckCoordinator)

	/**
	The process of checking apps for updates has started
	- parameter numberOfApps: The number of apps that will be checked
	*/
	func updateChecker(_ updateChecker: UpdateCheckCoordinator, didStartCheckingApps numberOfApps: Int)

	/// Indicates that a single app has been checked.
	func updateChecker(_ updateChecker: UpdateCheckCoordinator, didCheckApp: App)

	/// Called after the update checker finished checking for updates.
	func updateCheckerDidFinishCheckingForUpdates(_ updateChecker: UpdateCheckCoordinator)
	
}

/**
 UpdateCheckCoordinator handles the logic for checking for updates.
 Each new method of checking for updates should be implemented in its own extension and then included in the `updateMethods` array
 */
class UpdateCheckCoordinator {
    
    typealias UpdateCheckerCallback = (_ app: App.Bundle) -> Void
	
	/// The object holding the apps found by the checker.
	var appProvider: AppProviding {
		return self.dataStore
	}
        
	
	// MARK: - Initialization
	
	/// The shared instance of the update checker.
	static let shared = UpdateCheckCoordinator()
	
	
	// MARK: - Update Checking
	
    enum Trigger { case launch, manual, scheduled, directory }
    private(set) var isChecking = false
    private var needsRescan = false
    private var initial = true
    weak var progressDelegate: UpdateCheckProgressReporting?
    var onCompletion: ((Trigger, [App]) -> Void)?
    var currentApps: [App] { dataStore.snapshot() }

    private lazy var library = AppLibrary { [weak self] in
        DispatchQueue.main.async { self?.run(.directory) }
    }
    private let dataStore = AppDataStore()
    private let updateOperationQueue: OperationQueue = {
        let queue = OperationQueue()
        queue.maxConcurrentOperationCount = 10
        return queue
    }()

    func run(_ trigger: Trigger = .manual) {
        dispatchPrecondition(condition: .onQueue(.main))
        guard !isChecking else {
            if trigger == .directory { needsRescan = true }
            return
        }
        isChecking = true
        progressDelegate?.updateCheckerDidStartScanningForApps(self)
        if initial {
            initial = false
            DispatchQueue.global(qos: .userInitiated).async {
                self.dataStore.restoreIfEmpty(LaunchCache.shared.read())
                DispatchQueue.main.async { self.startScan(.launch) }
            }
        } else {
            startScan(trigger)
        }
    }

    private func startScan(_ trigger: Trigger) {
        library.scan { bundles in
            let changed = self.dataStore.set(appBundles: bundles)
            let targets = trigger == .directory ? changed.map(\.bundle) : Array(bundles)
            let repository = targets.isEmpty ? nil : UpdateRepository.newRepository()
            let results = DispatchGroup()
            let operations = targets.compactMap { bundle -> UpdateCheckerOperation? in
                results.enter()
                let operation = Self.operation(forChecking: bundle, repository: repository) { result in
                    if let app = self.dataStore.set(result, for: bundle) {
                        DispatchQueue.main.async { self.progressDelegate?.updateChecker(self, didCheckApp: app) }
                    }
                    results.leave()
                }
                if operation == nil { results.leave() }
                return operation
            }
            DispatchQueue.main.async {
                self.progressDelegate?.updateChecker(self, didStartCheckingApps: operations.count)
            }
            self.updateOperationQueue.addOperations(operations, waitUntilFinished: false)
            // OperationQueue can finish before its completion blocks run.
            results.notify(queue: .main) {
                let apps = self.currentApps
                DispatchQueue.global(qos: .utility).async { LaunchCache.shared.save(apps) }
                self.isChecking = false
                self.progressDelegate?.updateCheckerDidFinishCheckingForUpdates(self)
                self.onCompletion?(trigger, apps)
                if self.needsRescan {
                    self.needsRescan = false
                    self.run(.directory)
                }
            }
        }
    }
}

// MARK: - Update Checking Operations

extension UpdateCheckCoordinator {
	
	/// List of available update checking operations.
	private static var availableOperations: [UpdateCheckerOperation.Type] {
		return [
			AppStoreUpdateCheckerOperation.self,
			SparkleUpdateCheckerOperation.self,
			HomebrewCheckerOperation.self
		]
	}
	
	/// Returns the update source for the app at the given url.
	static func source(forAppAt url: URL) -> App.Source? {
		return self.availableOperations.first { $0.canPerformUpdateCheck(forAppAt: url) }?.sourceType
	}
	
	/// Returns the update check operation for the given app bundle.
	static func operation(forChecking bundle: App.Bundle, repository: UpdateRepository?, completion: @escaping UpdateCheckerOperation.UpdateCheckerCompletionBlock) -> UpdateCheckerOperation? {
		if bundle.source != .appStore, repository?.cask(for: bundle) != nil {
            return HomebrewCheckerOperation(with: bundle, repository: repository, completionBlock: completion)
        }
		return self.availableOperations.first { $0.sourceType == bundle.source }?.init(with: bundle, repository: repository, completionBlock: completion)
	}
	
}
