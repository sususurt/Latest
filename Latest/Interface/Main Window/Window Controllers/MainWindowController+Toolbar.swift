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
		// Keep the status and adjacent actions on the sidebar side of the separator.
		[.flexibleSpace, .progressIndicatorItem, .checkForUpdatesActionItem,
		 .updateAllActionItem, .sidebarTrackingSeparator]
	}
	
	func toolbarAllowedItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] {
		toolbarDefaultItemIdentifiers(toolbar)
	}
	
	func toolbar(_ toolbar: NSToolbar, itemForItemIdentifier itemIdentifier: NSToolbarItem.Identifier, willBeInsertedIntoToolbar flag: Bool) -> NSToolbarItem? {
		if itemIdentifier == .progressIndicatorItem { return checkProgress }

		let item = NSToolbarItem(itemIdentifier: itemIdentifier)
		switch itemIdentifier {
		case .checkForUpdatesActionItem:
			item.image = NSImage(systemSymbolName: "arrow.clockwise", accessibilityDescription: nil)
			item.toolTip = NSLocalizedString("CheckForUpdatesToolbarItemToolTip", comment: "Tool tip of a toolbar button that checks for updates")
			item.action = #selector(reload(_:))
		case .updateAllActionItem:
			item.image = NSImage(named: "custom.arrow.down.square.stack")
			item.toolTip = NSLocalizedString("UpdateAllToolbarItemToolTip", comment: "Tool tip of a toolbar button that performs updates for all apps with update available")
			item.action = #selector(updateAll(_:))
		default:
			return nil
		}
		
		item.label = item.toolTip ?? ""
		return item
	}
	
}

/// The status indicator sits outside the native glass group for the two actions.
final class UpdateCheckProgressItem: NSToolbarItem {
	private let indicator = NSProgressIndicator()

	init() {
		super.init(itemIdentifier: .progressIndicatorItem)
		label = enhancedText("Checking for updates", "正在检查更新")
		indicator.setAccessibilityLabel(label)
		indicator.controlSize = .small
		indicator.style = .spinning
		indicator.sizeToFit()
		view = indicator
		isBordered = false
		visibilityPriority = .low
		setVisible(false)
	}

	private func setVisible(_ visible: Bool) {
		if #available(macOS 15.0, *) {
			isHidden = !visible
		} else {
			indicator.isHidden = !visible
		}
	}

	func start() {
		indicator.isIndeterminate = true
		setVisible(true)
		indicator.startAnimation(nil)
	}

	func setAppCount(_ count: Int) {
		indicator.isIndeterminate = false
		indicator.doubleValue = 0
		indicator.maxValue = Double(max(1, count))
	}

	func advance() {
		indicator.increment(by: 1)
	}

	func stop() {
		indicator.stopAnimation(nil)
		setVisible(false)
	}
}

private extension NSToolbarItem.Identifier {
	/// The item showing the progress indicator.
	static let progressIndicatorItem = NSToolbarItem.Identifier("latest.reloadProgressIndicatorItem")

	/// Action for checking for updates
	static let checkForUpdatesActionItem = NSToolbarItem.Identifier("latest.checkForUpdatesActionItem")
	
	/// Action for updating all apps.
	static let updateAllActionItem = NSToolbarItem.Identifier("latest.updateAllActionItem")
}
