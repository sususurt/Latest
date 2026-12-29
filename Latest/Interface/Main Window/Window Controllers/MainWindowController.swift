//
//  MainWindowController.swift
//  Latest
//
//  Created by Max Langer on 27.02.17.
//  Copyright © 2017 Max Langer. All rights reserved.
//

import Cocoa

/**
 This class controls the main window of the app. It includes the list of apps that have an update available as well as the release notes for the specific update.
 */
class MainWindowController: NSWindowController, NSMenuItemValidation, NSMenuDelegate, UpdateCheckProgressReporting {
    
	/// Encapsulates the main window items with their according tag identifiers
	private enum MainMenuItem: Int {
		case latest = 0, file, edit, view, window, help
	}
    
    /// The list view holding the apps
    lazy var listViewController : UpdateTableViewController = {
		let splitViewController = self.contentViewController as? NSSplitViewController
        guard let firstItem = splitViewController?.splitViewItems[0], let controller = firstItem.viewController as? UpdateTableViewController else {
                return UpdateTableViewController()
        }
		
		// Override sidebar collapsing behavior
		firstItem.canCollapse = false
        
        return controller
    }()
    
    /// The detail view controller holding the release notes
    lazy var releaseNotesViewController : ReleaseNotesViewController = {
        guard let splitViewController = self.contentViewController as? NSSplitViewController,
            let secondItem = splitViewController.splitViewItems[1].viewController as? ReleaseNotesViewController else {
                return ReleaseNotesViewController()
        }
        
        return secondItem
    }()
    
	let refreshItem = RefreshToolbarItem()

    /// The button that triggers an reload/recheck for updates
    @IBOutlet weak var reloadTouchBarButton: NSButton!
    
    override func windowDidLoad() {
        super.windowDidLoad()
    
		self.window?.titlebarAppearsTransparent = true
		self.window?.title = enhancedText("Latest Enhanced", "Latest 增强版")
		Automation.shared.window = window
		self.window?.toolbarStyle = .unified
		
		// Set ourselves as the view menu delegate
		NSApplication.shared.mainMenu?.item(at: MainMenuItem.view.rawValue)?.submenu?.delegate = self
		
		UpdateCheckCoordinator.shared.progressDelegate = self
        
        self.window?.makeFirstResponder(self.listViewController)
        self.window?.delegate = self
        
        if ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] == nil {
            self.listViewController.checkForUpdates()
        }
        self.listViewController.releaseNotesViewController = self.releaseNotesViewController
		self.releaseNotesViewController.list = self.listViewController
		window?.contentMinSize = NSSize(width: 740, height: 420)

        if let splitViewController = self.contentViewController as? NSSplitViewController {
			let sidebar = splitViewController.splitViewItems[0]
			sidebar.minimumThickness = 300
			sidebar.maximumThickness = 460
			sidebar.preferredThicknessFraction = 0.36
			// Give the overview room on first launch, then honor user resizing.
			let frameName = "LatestOverviewWindow"
			if let window, !window.setFrameUsingName(frameName) {
				let screen = window.screen?.visibleFrame.size ?? NSSize(width: 960, height: 600)
				window.setContentSize(NSSize(width: min(960, screen.width * 0.9),
											 height: min(600, screen.height * 0.88)))
				window.center()
				splitViewController.splitView.setPosition(window.frame.width * 0.36, ofDividerAt: 0)
			}
			window?.setFrameAutosaveName(frameName)
			splitViewController.splitView.autosaveName = "LatestOverviewSplitView"
			
            let detailItem = splitViewController.splitViewItems[1]
            detailItem.collapseBehavior = .preferResizingSplitViewWithFixedSiblings
        }
    }

    
    // MARK: - Action Methods
    
	@objc func showOverview() {
		listViewController.searchField.stringValue = ""
		listViewController.selectApp(at: nil)
		listViewController.queueSnapshot()
		window?.makeFirstResponder(listViewController.tableView)
	}

	@objc func showPreferences() {
		SettingsTabViewController.show(.general)
	}

	lazy var listOptionsMenu: NSMenu = {
		let menu = NSMenu()
		menu.delegate = self
		return menu
	}()

    /// Reloads the list / checks for updates
    @IBAction func reload(_ sender: Any?) {
        self.listViewController.checkForUpdates()
    }
    
    /// Open all apps that have an update available. If apps from the Mac App Store are there as well, open the Mac App Store
    @IBAction func updateAll(_ sender: Any?) {
		let apps = UpdateCheckCoordinator.shared.appProvider.updatableApps
		
		// Check if there are app store updates
		if apps.contains(where: { $0.bundle.source == .appStore }) {
			do {
				try AppStoreUpdateOperation.prepareForUpdates()
			} catch {
				let updatesPage = URL(string: "macappstore://apps.apple.com/updates")!
				if !AppStoreUpdateSettings.alwaysPerformManualUpdates.active {
					UpdateInstallHelperAlert.present(with: error, fallbackURL: updatesPage)
				} else {
					NSWorkspace.shared.open(updatesPage)
				}
			}
		}
		
		// Iterate all updatable apps and perform update
		apps.forEach({ app in
			if !app.isUpdating {
				app.performUpdate(isBulkUpdate: true)
			}
		})
    }
    	
	@IBAction func performFindPanelAction(_ sender: Any?) {
		self.window?.makeFirstResponder(self.listViewController.searchField)
	}
    
	@IBAction func visitWebsite(_ sender: NSMenuItem?) {
		NSWorkspace.shared.open(URL(string: "https://max.codes/latest")!)
    }
	
	@IBAction func donate(_ sender: NSMenuItem?) {
		NSWorkspace.shared.open(URL(string: "https://max.codes/latest/donate/")!)
	}
    
	fileprivate func validate(_ selector: Selector) -> Bool {
		switch selector {
		case #selector(updateAll(_:)):
			hasUpdatesAvailable
		case #selector(reload(_:)):
			!isRunningUpdateCheck
		default:
			true
		}
	}
	
    
    // MARK: Menu Item

    func validateMenuItem(_ menuItem: NSMenuItem) -> Bool {
        guard let action = menuItem.action else {
            return true
        }
        
        switch action {
		// Only allow the find item
		case #selector(performFindPanelAction(_:)):
			return menuItem.tag == 1
        default:
            return validate(action)
        }
    }
    
    func menuNeedsUpdate(_ menu: NSMenu) {
		if menu === listOptionsMenu {
			menu.removeAllItems()
			let heading = enhancedText("Sort By", "排序方式")
			if #available(macOS 14, *) {
				menu.addItem(.sectionHeader(title: heading))
			} else {
				menu.addItem(withTitle: heading, action: nil, keyEquivalent: "")
			}
			sortByMenuItems.forEach { menu.addItem($0) }
			menu.addItem(.separator())
			menu.addItem(withTitle: enhancedText("Show Installed Apps", "显示已安装的应用"),
						 action: #selector(toggleShowInstalledUpdates(_:)), keyEquivalent: "")
			menu.addItem(withTitle: enhancedText("Show Ignored Apps", "显示已忽略的应用"),
						 action: #selector(toggleShowIgnoredUpdates(_:)), keyEquivalent: "")
			menu.items.forEach { $0.target = self }
		}
        menu.items.forEach { (menuItem) in
			// Sort By menu constructed dynamically
			if menuItem.identifier == NSUserInterfaceItemIdentifier(rawValue: "sortByMenu") {
				menuItem.submenu?.items = sortByMenuItems
			}

            guard let action = menuItem.action else { return }
            
            switch action {
			case #selector(toggleShowInstalledUpdates(_:)):
                menuItem.state = AppListSettings.shared.showInstalledUpdates ? .on : .off
			case #selector(toggleShowIgnoredUpdates(_:)):
                menuItem.state = AppListSettings.shared.showIgnoredUpdates ? .on : .off
            default:
                ()
            }
		}
    }
	
	private var sortByMenuItems: [NSMenuItem] {
		AppListSettings.SortOptions.allCases.map { order in
			let item = NSMenuItem(title: order.displayName, action: #selector(changeSortOrder), keyEquivalent: "")
			item.representedObject = order
			item.state = AppListSettings.shared.sortOrder == order ? .on : .off
			
			return item
		}
	}
    
    
    // MARK: - Update Checker Progress Delegate
	
	func updateCheckerDidStartScanningForApps(_ updateChecker: UpdateCheckCoordinator) {
		refreshItem.start()
		isRunningUpdateCheck = true
	}

	func updateChecker(_ updateChecker: UpdateCheckCoordinator, didStartCheckingApps numberOfApps: Int) {
		refreshItem.setAppCount(numberOfApps)
	}

	func updateChecker(_ updateChecker: UpdateCheckCoordinator, didCheckApp: App) {
		refreshItem.advance()
	}

	func updateCheckerDidFinishCheckingForUpdates(_ updateChecker: UpdateCheckCoordinator) {
		refreshItem.stop()
		isRunningUpdateCheck = false
	}

	// MARK: - Actions
	
	@IBAction func changeSortOrder(_ sender: NSMenuItem?) {
		AppListSettings.shared.sortOrder = sender?.representedObject as! AppListSettings.SortOptions
	}

	@IBAction func toggleShowInstalledUpdates(_ sender: NSMenuItem?) {
		AppListSettings.shared.showInstalledUpdates.toggle()
	}
	
	@IBAction func toggleShowIgnoredUpdates(_ sender: NSMenuItem?) {
		AppListSettings.shared.showIgnoredUpdates.toggle()
	}

	
	// MARK: - Accessors
	
	/// Whether there are any updatable apps.
	private var hasUpdatesAvailable: Bool {
		!UpdateCheckCoordinator.shared.appProvider.updatableApps.isEmpty
	}
	
	/// Whether an update check is currently running
	private var isRunningUpdateCheck: Bool = false {
		didSet {
			self.reloadTouchBarButton?.isEnabled = !isRunningUpdateCheck
			listViewController.updateCheckStatus()
			window?.toolbar?.validateVisibleItems()
		}
	}

    
    // MARK: - Private Methods
    	
    private func showReleaseNotes(_ show: Bool, animated: Bool) {
        guard let splitViewController = self.contentViewController as? NSSplitViewController else {
            return
        }
        
        let detailItem = splitViewController.splitViewItems[1]
        
        if animated {
            detailItem.animator().isCollapsed = !show
        } else {
            detailItem.isCollapsed = !show
        }
        
        if !show {
            // Deselect current app
            self.listViewController.selectApp(at: nil)
        }
    }
	
}

extension MainWindowController: NSWindowDelegate {
    func windowShouldClose(_ sender: NSWindow) -> Bool {
        guard Automation.shared.keepRunning else { return true }
        sender.orderOut(nil)
        return false
    }
	
	@available(macOS, deprecated: 11.0)
	func window(_ window: NSWindow, willPositionSheet sheet: NSWindow, using rect: NSRect) -> NSRect {
		// Always position sheets at the top of the window, ignoring toolbar insets
		return NSRect(x: rect.minX, y: window.frame.height, width: rect.width, height: rect.height)
	}
    
}

extension MainWindowController: NSToolbarItemValidation {
	func validateToolbarItem(_ item: NSToolbarItem) -> Bool {
		guard let action = item.action else { return true }
		return validate(action)
	}
}
