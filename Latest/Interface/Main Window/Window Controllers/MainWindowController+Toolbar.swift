//
//  MainWindowController+Toolbar.swift
//  Latest
//
//  Created by Max Langer on 11.10.25.
//  Copyright © 2025 Max Langer. All rights reserved.
//

import AppKit

extension MainWindowController: NSToolbarDelegate {
	
	// MARK: - Toolbar Delegate
	
	func toolbarDefaultItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] {
		[.flexibleSpace, .overview, .listOptions, .sidebarTrackingSeparator, .flexibleSpace,
		 .checkForUpdatesActionItem, .updateAllActionItem, .space, .settings]
	}
	
	func toolbarAllowedItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] {
		toolbarDefaultItemIdentifiers(toolbar)
	}
	
	func toolbar(_ toolbar: NSToolbar, itemForItemIdentifier itemIdentifier: NSToolbarItem.Identifier, willBeInsertedIntoToolbar flag: Bool) -> NSToolbarItem? {
		switch itemIdentifier {
		case .overview, .settings:
			let home = itemIdentifier == .overview
			let item = NSToolbarItem(itemIdentifier: itemIdentifier)
			item.label = home ? enhancedText("Overview", "概览") : enhancedText("Settings", "设置")
			item.image = NSImage(systemSymbolName: home ? "house" : "gearshape", accessibilityDescription: nil)
			item.toolTip = item.label
			item.target = self
			item.action = home ? #selector(showOverview) : #selector(showPreferences)
			return item
		case .listOptions:
			let item = NSMenuToolbarItem(itemIdentifier: itemIdentifier)
			item.label = enhancedText("Sort and Filter", "排序与筛选")
			item.toolTip = item.label
			item.image = NSImage(systemSymbolName: "line.3.horizontal.decrease.circle", accessibilityDescription: nil)
			item.showsIndicator = false
			item.menu = listOptionsMenu
			return item
		case .checkForUpdatesActionItem:
			return refreshItem
		case .updateAllActionItem:
			let item = NSToolbarItem(itemIdentifier: itemIdentifier)
			item.image = NSImage(named: "custom.arrow.down.square.stack")
			item.label = NSLocalizedString("UpdateAllToolbarItemToolTip", comment: "Update all available apps")
			item.toolTip = item.label
			item.action = #selector(updateAll(_:))
			return item
		default:
			return nil
		}
	}
}

/// Keep one button in the responder chain throughout the check, including in toolbar overflow.
final class RefreshToolbarItem: NSToolbarItem {
	private let button = NSButton()
	private let indicator = NSProgressIndicator()
	static var checkingLabel: String { enhancedText("Checking for updates…", "正在检查更新…") }

	init() {
		super.init(itemIdentifier: .checkForUpdatesActionItem)
		label = NSLocalizedString("CheckForUpdatesToolbarItemToolTip", comment: "Check for updates")
		button.bezelStyle = .toolbar
		button.title = ""
		button.imagePosition = .imageOnly
		button.image = NSImage(systemSymbolName: "arrow.clockwise", accessibilityDescription: nil)
		button.sizeToFit()
		// AppKit measures a custom button outside the toolbar. Reserve a full
		// regular glass control on macOS 26, and the fitted width on older systems.
		var width = button.frame.width
		if #available(macOS 26, *) { width = max(36, width) }
		button.widthAnchor.constraint(equalToConstant: width).isActive = true
		view = button
		action = #selector(MainWindowController.reload(_:))
		isBordered = true

		indicator.style = .spinning
		indicator.controlSize = .small
		indicator.translatesAutoresizingMaskIntoConstraints = false
		button.addSubview(indicator)
		NSLayoutConstraint.activate([
			indicator.centerXAnchor.constraint(equalTo: button.centerXAnchor),
			indicator.centerYAnchor.constraint(equalTo: button.centerYAnchor)
		])
		stop()
	}

	func start() {
		isEnabled = false
		button.imagePosition = .noImage
		toolTip = Self.checkingLabel
		button.setAccessibilityLabel(Self.checkingLabel)
		indicator.isIndeterminate = true
		indicator.isHidden = false
		indicator.startAnimation(nil)
	}

	func setAppCount(_ count: Int) {
		guard count > 0 else { return }
		indicator.doubleValue = 0
		indicator.maxValue = Double(count)
		indicator.isIndeterminate = false
	}

	func advance() {
		indicator.increment(by: 1)
		let fraction = indicator.doubleValue / indicator.maxValue
		button.setAccessibilityValue(fraction.formatted(.percent.precision(.fractionLength(0))))
	}

	func stop() {
		indicator.stopAnimation(nil)
		indicator.isHidden = true
		button.imagePosition = .imageOnly
		button.setAccessibilityValue(nil)
		button.setAccessibilityLabel(label)
		toolTip = label
		isEnabled = true
	}
}

private extension NSToolbarItem.Identifier {
	static let overview = NSToolbarItem.Identifier("latest.overview")
	static let listOptions = NSToolbarItem.Identifier("latest.listOptions")
	static let settings = NSToolbarItem.Identifier("latest.settings")

	/// Action for checking for updates
	static let checkForUpdatesActionItem = NSToolbarItem.Identifier("latest.checkForUpdatesActionItem")
	
	/// Action for updating all apps.
	static let updateAllActionItem = NSToolbarItem.Identifier("latest.updateAllActionItem")
}
