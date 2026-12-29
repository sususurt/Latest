//
//  HomebrewCheckerOperation.swift
//  Latest
//
//  Created by Max Langer on 12.03.22.
//  Copyright © 2022 Max Langer. All rights reserved.
//

import Cocoa

/// The operation for checking for updates via Homebrew.
class HomebrewCheckerOperation: StatefulOperation, UpdateCheckerOperation, @unchecked Sendable {
	
	static var sourceType: App.Source {
		return .none
	}
	
	/// The bundle to be checked for updates.
	private let bundle: App.Bundle
	
	/// The update fetched during the checking operation.
	fileprivate var update: App.Update?
	
	private let repository: UpdateRepository?
	
	static func canPerformUpdateCheck(forAppAt url: URL) -> Bool {
		return true
	}
		
	required init(with bundle: App.Bundle, repository: UpdateRepository?, completionBlock: @escaping UpdateCheckerCompletionBlock) {
		self.bundle =  bundle
		self.repository = repository
		
		super.init()
		
		self.completionBlock = {
			if let update = self.update {
				completionBlock(.success(update))
			} else {
				completionBlock(.failure(self.error ?? LatestError.updateInfoUnavailable))
			}
		}
	}
	
	
	// MARK: - Operation

	override func execute() {
		guard let repository else {
			self.finish()
			return
		}
		
        repository.updateInfo(for: bundle) { [self] entry, owner in
            defer { finish() }
            guard let entry else { return }
            let action: App.Update.Action
            if let owner, !entry.containsInstaller, entry.token == owner.token {
                action = .builtIn { app in
                    UpdateQueue.shared.addOperation(HomebrewUpdateOperation(app: app, cask: owner))
                }
            } else {
                action = .external(label: bundle.name) { $0.open() }
            }
            update = App.Update(app: bundle, remoteVersion: entry.version, minimumOSVersion: entry.minimumOSVersion,
                                source: .homebrew, date: nil, releaseNotes: nil, updateAction: action)
        }
    }
}
