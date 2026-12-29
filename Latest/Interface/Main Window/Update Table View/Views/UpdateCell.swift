//
//  UpdateCell.swift
//  Latest
//
//  Created by Max Langer on 26.02.17.
//  Copyright © 2017 Max Langer. All rights reserved.
//

import Cocoa

/**
 The cell that is used in the list of available updates
 */
class UpdateCell: NSTableCellView {
	
	// MARK: - View Lifecycle
	
	/// The label displaying the current version of the app
	@IBOutlet private weak var nameTextField: NSTextField!

    /// The label displaying the current version of the app
    @IBOutlet private weak var currentVersionTextField: NSTextField!
    
    /// The label displaying the newest version available for the app
    @IBOutlet private weak var newVersionTextField: NSTextField!
	
	/// The stack view holding the cells contents.
	@IBOutlet private weak var contentStackView: NSStackView!
	
	/// Label displaying the last modified/update date for the app.
	@IBOutlet private weak var dateTextField: NSTextField!
	
	/// The button handling the update of the app.
	@IBOutlet private weak var updateButton: UpdateButton!
	
	/// Image view displaying a status indicator for the support status of the app.
	@IBOutlet private weak var supportStateImageView: NSImageView!
	
	
	// MARK: - Update Progress
	
	/// The app represented by this cell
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
					guard let self = self else { return }
					self.supportStateImageView.isHidden = !self.showSupportState
                    self.display(progress)
				}
			}
		
			self.updateButton.app = self.app
			self.updateContents()
            if let app { display(UpdateQueue.shared.state(for: app.identifier)) }
		}
	}
	
	var filterQuery: String? {
		didSet {
			if filterQuery != oldValue {
				self.updateTitle()
			}
		}
	}
	
	
	// MARK: - Utilities
	
	/// A date formatter for preparing the update date.
	private lazy var dateFormatter: DateFormatter = {
		let dateFormatter = DateFormatter()
		dateFormatter.timeStyle = .none
		dateFormatter.dateStyle = .short
		dateFormatter.doesRelativeDateFormatting = true
		
		return dateFormatter
	}()
	
	private func updateContents() {
		guard let app = self.app, let versionInformation = app.localizedVersionInformation else { return }
		
		self.updateTitle()
		
		// Update the contents of the cell
        self.currentVersionTextField.stringValue = versionInformation.current
		self.newVersionTextField.stringValue = versionInformation.new ?? ""
        self.newVersionTextField.isHidden = !app.updateAvailable
		self.dateTextField.stringValue = dateFormatter.string(from: app.updateDate)
		
		// Support state
		supportStateImageView.isHidden = !showSupportState
		if showSupportState {
			supportStateImageView.image = app.source.supportState.statusImage
			supportStateImageView.toolTip = app.source.supportState.label
		}
	}
	
	/// Whether the status indicator for the apps support state should be visible.
	private func display(_ state: UpdateOperation.ProgressState) {
        guard let app else { return }
        let status: String
        switch state {
        case .pending: status = enhancedText("Queued", "排队中")
        case .initializing: status = enhancedText("Preparing…", "准备中…")
        case .downloading(let amount, let total):
            status = total > 0 ? String(format: "%.0f%%", 100 * Double(amount) / Double(total)) : enhancedText("Downloading…", "下载中…")
        case .extracting: status = enhancedText("Extracting…", "正在解压…")
        case .installing: status = enhancedText("Installing…", "正在安装…")
        case .cancelling: status = enhancedText("Stopping…", "正在停止…")
        case .error: status = enhancedText("Failed", "更新失败")
        case .none:
            status = app.source.sourceName ?? dateFormatter.string(from: app.updateDate)
        }
        dateTextField.stringValue = status
        dateTextField.toolTip = dateFormatter.string(from: app.updateDate)
        dateTextField.textColor = app.updateAvailable ? .controlAccentColor : .secondaryLabelColor
        nameTextField.font = .systemFont(ofSize: 13, weight: .semibold)
    }

    private var showSupportState: Bool {
		guard let app else { return false }
		
		let isUpdating = switch UpdateQueue.shared.state(for: app.identifier) {
		case .none, .error: false
		default : true
		}
		
		return !isUpdating && (AppListSettings.shared.includeAppsWithLimitedSupport || AppListSettings.shared.includeUnsupportedApps)
	}
	    
	private func updateTitle() {
		self.nameTextField.attributedStringValue = self.app?.highlightedName(for: self.filterQuery) ?? NSAttributedString()
	}
}
