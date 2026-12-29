//
//  UpdateButton.swift
//  Latest
//
//  Created by Max Langer on 1.12.20.
//  Copyright © 2020 Max Langer. All rights reserved.
//

import Cocoa

/// The button controlling and displaying the entire update procedure.
class UpdateButton: NSButton {

	/// Internal state that represents the current display mode
	private enum InterfaceState {
		/// No update progress should be shown.
		case none
		
		/// A state where the update button should be shown.
		case update, external
		
		/// A state where the open button should be shown.
		case open
		
		/// A progress bar should be shown.
		case progress
		
		/// An indeterminate progress should be shown.
		case indeterminate
		
		/// An error should be shown.
		case error
		
		var contentType: UpdateButtonCell.ContentType {
			switch self {
			case .none:
				return .none
			case .update, .external, .open, .error:
				return .button
			case .progress:
				return .progress
			case .indeterminate:
				return .indeterminate
			}
		}
	}
	
	/// Whether an action button such as "Open" or "Update" should be displayed
	@IBInspectable var showActionButton: Bool = true
	
	/// The app for which update progress should be displayed.
	var app: App? {
		willSet {
			// Remove observer from existing app
			if let app = self.app {
				UpdateQueue.shared.removeObserver(self, for: app.identifier)
			}
		}
		
		didSet {
			if let app = self.app {
				UpdateQueue.shared.addObserver(self, to: app.identifier) { [weak self] progress in
					self?.updateInterface(with: progress)
				}
			} else {
				self.isHidden = true
			}
		}
	}
	
	/// The cell handling the drawing for this button.
	var contentCell: UpdateButtonCell {
		return self.cell as! UpdateButtonCell
	}
	
	/// Temporary reference to the last occurred error.
	private var error: Error?
	
	
	// MARK: - Initialization
	
	override func awakeFromNib() {
		super.awakeFromNib()
		
		target = self
		action = #selector(performAction(_:))
		bezelStyle = .push
		imageHugsTitle = true
		contentTintColor = nil
	}
	
	deinit {
		if let app = self.app {
			UpdateQueue.shared.removeObserver(self, for: app.identifier)
		}
	}

	
	// MARK: - Interface Updates
	
	override var intrinsicContentSize: NSSize {
		if isBordered { return super.intrinsicContentSize }
		return NSSize(width: 31, height: 31)
	}

	/// Updates the UI state with the given progress definition.
	private func updateInterface(with state: UpdateOperation.ProgressState) {
		switch state {
		case .none:
			if let app, app.updateAvailable {
				updateInterfaceVisibility(with: app.externalUpdaterName == nil ? .update : .external)
			} else {
				updateInterfaceVisibility(with: showActionButton && app != nil ? .open : .none)
			}
		
		case .pending:
			self.updateInterfaceVisibility(with: .indeterminate)
			self.toolTip = NSLocalizedString("WaitingUpdateStatus", comment: "Update progress state of waiting to start an update")
		
		case .initializing:
			self.updateInterfaceVisibility(with: .indeterminate)
			self.toolTip = NSLocalizedString("InitializingUpdateStatus", comment: "Update progress state of initializing an update")
		
		case .downloading(let loadedSize, let totalSize):
			self.updateInterfaceVisibility(with: .progress)
			
			// Downloading goes to 75% of the progress
			self.contentCell.updateProgress = (Double(loadedSize) / Double(max(1, totalSize))) * 0.75
			
			let byteFormatter = ByteCountFormatter()
			byteFormatter.countStyle = .file
			
			let formatString = NSLocalizedString("DownloadingUpdateStatus", comment: "Update progress state of downloading an update. The first %@ stands for the already downloaded bytes, the second one for the total amount of bytes. One expected output would be 'Downloading 3 MB of 21 MB'")
			self.toolTip = String.localizedStringWithFormat(formatString, byteFormatter.string(fromByteCount: loadedSize), byteFormatter.string(fromByteCount: totalSize))
		
		case .extracting(let progress):
			self.updateInterfaceVisibility(with: .progress)
			
			// Extracting goes to 95%
			self.contentCell.updateProgress = 0.75 + (progress * 0.25)
			self.toolTip = NSLocalizedString("ExtractingUpdateStatus", comment: "Update progress state of extracting the downloaded update")
		
		case .installing:
			self.updateInterfaceVisibility(with: .indeterminate)
			self.toolTip = NSLocalizedString("InstallingUpdateStatus", comment: "Update progress state of installing an update")
		
		case .error(let error):
			self.updateInterfaceVisibility(with: self.showActionButton ? .error : .none)
			self.error = error
		
		case .cancelling:
			self.updateInterfaceVisibility(with: .indeterminate)
			self.toolTip = NSLocalizedString("CancellingUpdateStatus", comment: "Update progress state of cancelling an update")
		}
	}
	
	/// Updates the visibility of single views with the given state.
	private var interfaceState: InterfaceState = .none
	private func updateInterfaceVisibility(with state: InterfaceState) {
		self.isHidden = (state == .none)

		// Nothing to update
		guard self.interfaceState != state || self.contentCell.contentType != state.contentType else {
			return
		}
		
		self.interfaceState = state
		self.contentCell.contentType = state.contentType
		
		// Let AppKit size and draw the action. Progress and errors use the compact custom cell.
		toolTip = nil
		let opensApp = state == .open || state == .external
		isBordered = opensApp || state == .update
		controlSize = isBordered ? (showActionButton ? .large : .small) : .regular
		bezelColor = state == .update ? .controlAccentColor : nil
		if #available(macOS 26.0, *) {
			tintProminence = state == .update ? .primary : .automatic
		}

		switch state {
		case .update:
			title = NSLocalizedString("UpdateAction", comment: "Action to update a given app.")
			image = nil
		case .open, .external:
			title = NSLocalizedString("OpenAction", comment: "Action to open a given app.")
			image = showActionButton ? NSImage(systemSymbolName: "arrow.up.forward", accessibilityDescription: nil) : nil
		case .error:
			title = ""
			image = NSImage(systemSymbolName: "exclamationmark.triangle.fill", accessibilityDescription: NSLocalizedString("ErrorButtonAccessibilityTitle", comment: "Description of button that opens an error dialogue."))
		default:
			title = ""
			image = nil
		}
		imagePosition = image == nil ? .noImage : (opensApp ? .imageTrailing : .imageOnly)
		invalidateIntrinsicContentSize()
		needsDisplay = true
	}

	// MARK: - Actions
	
	@objc func performAction(_ sender: UpdateButton) {
		switch self.interfaceState {
		case .update, .external:
			self.app?.performUpdate()
		case .open:
			self.app?.open()
		case .progress, .indeterminate:
			self.app?.cancelUpdate()
		case .error:
			self.presentErrorModally()
			
		// Do nothing in the other states
		default:
			()
		}
	}
	
}

// MARK: - Error Handling

private extension UpdateButton {
	
	/// Responses to error alerts shown to the user.
	enum ErrorAlertResponse: Int {
		/// The update operation should be rescheduled.
		case retry = 1000
		
		/// No further action is required.
		case cancel = 1001
	}
	
	/// Presents the stored error as modal alert.
	private func presentErrorModally() {
		if let error = self.error, let window = self.window, let failedApp = self.app {
			self.alert(for: error).beginSheetModal(for: window) { (response) in
				switch ErrorAlertResponse(rawValue: response.rawValue) {
				case .retry:
					failedApp.performUpdate()
				case .cancel, .none:
					()
				}
			}
		}
	}
	
	/// Configures and returns an alert for the given error.
	private func alert(for error: Error) -> NSAlert {
		let alert = NSAlert()
		alert.alertStyle = .informational
		
		let message = NSLocalizedString("UpdateErrorAlertTitle", comment: "Title of alert stating that an error occurred during an app update. The placeholder %@ will be replaced with the name of the app.")
		alert.messageText = String.localizedStringWithFormat(message, self.app!.name)
		
		alert.informativeText = error.localizedDescription
		
		alert.addButton(withTitle: NSLocalizedString("RetryAction", comment: "Button to retry an update in an error dialogue"))
		alert.addButton(withTitle: NSLocalizedString("CancelAction", comment: "Cancel button in an update dialogue"))
		
		return alert
	}
	
}
