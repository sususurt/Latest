//
//  GeneralSettingsViewController.swift
//  Latest
//
//  Created by Max Langer on 27.12.24.
//  Copyright © 2024 Max Langer. All rights reserved.
//

import AppKit

/// Controller for settings of the General tab.
class GeneralSettingsViewController: SettingsTabItemViewController {
	override func viewDidLoad() {
		super.viewDidLoad()
		automationLabel.stringValue = enhancedText("Scheduled checks and notifications", "定时检查与通知")
		automationButton.title = enhancedText("Automation…", "自动化…")
	}
	
	// MARK: - Check Includes
	
	/// Whether apps with limited support should be included in the app list.
	@objc var includeAppsWithLimitedSupport: Bool {
		get {
			AppListSettings.shared.includeAppsWithLimitedSupport
		}
		set {
			AppListSettings.shared.includeAppsWithLimitedSupport = newValue
		}
	}
	
	/// Whether apps with no support should be included in the app list.
	@objc var includeUnsupportedApps: Bool {
		get {
			AppListSettings.shared.includeUnsupportedApps
		}
		set {
			AppListSettings.shared.includeUnsupportedApps = newValue
		}
	}
	
	
	// MARK: - Automation

	@IBOutlet private weak var automationLabel: NSTextField!
	@IBOutlet private weak var automationButton: NSButton!

	@IBAction func showAutomation(_ sender: Any) {
		Automation.shared.showSettings()
	}
}
