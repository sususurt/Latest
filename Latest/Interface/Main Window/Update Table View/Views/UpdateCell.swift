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
    
	
	/// The stack view holding the cells contents.
	@IBOutlet private weak var contentStackView: NSStackView!
	
	/// The update source gives way to progress while installing.
	@IBOutlet private weak var statusField: SourceBadgeField!
	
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
		guard let app else { return }
		
		self.updateTitle()
		
		nameTextField.font = .systemFont(ofSize: 13, weight: .semibold)
		statusField.toolTip = dateFormatter.string(from: app.updateDate)

		// Update the contents of the cell
		let version = app.localizedVersionInformation
		currentVersionTextField.stringValue = version?.compact(includeNew: app.updateAvailable) ?? "—"
		currentVersionTextField.toolTip = version?.combined(includeNew: app.updateAvailable)
		
		// Support state
		supportStateImageView.isHidden = !showSupportState
		if showSupportState {
			supportStateImageView.image = app.source.supportState.statusImage
			supportStateImageView.toolTip = app.source.supportState.label
		}
	}
	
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
            statusField.show(source: app.source, fallback: dateFormatter.string(from: app.updateDate))
            return
        }
        statusField.show(source: .none, fallback: status)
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

/// A static text field keeps its localized value available to VoiceOver, even on selected rows.
final class SourceBadgeField: NSTextField {
    // The vibrant sidebar otherwise composites both the text and fill as one gray mask.
    override var allowsVibrancy: Bool { false }

    private(set) var source: App.Source = .none

    func show(source: App.Source, fallback: String = "") {
        let value = source.sourceName ?? fallback
        guard self.source != source || stringValue != value else { return }
        self.source = source
        font = .systemFont(ofSize: 11, weight: source == .none ? .regular : .medium)
        textColor = .secondaryLabelColor
        stringValue = value
        invalidateIntrinsicContentSize()
        needsDisplay = true
    }

    override var intrinsicContentSize: NSSize {
        guard source != .none else { return super.intrinsicContentSize }
        let text = (stringValue as NSString).size(withAttributes: [.font: badgeFont])
        return NSSize(width: ceil(text.width) + 16, height: ceil(text.height) + 5)
    }

    private var badgeFont: NSFont { font ?? .systemFont(ofSize: 11, weight: .medium) }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        needsDisplay = true
    }

    override func draw(_ dirtyRect: NSRect) {
        let dark = effectiveAppearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
        guard let colors = source.badgeColors(dark: dark) else {
            super.draw(dirtyRect)
            return
        }

        let radius = bounds.height / 2
        colors.background.setFill()
        NSBezierPath(roundedRect: bounds, xRadius: radius, yRadius: radius).fill()
        let style = NSMutableParagraphStyle()
        style.alignment = .center
        style.lineBreakMode = .byTruncatingTail
        let label = NSAttributedString(string: stringValue, attributes: [
            .font: badgeFont, .foregroundColor: colors.foreground, .paragraphStyle: style
        ])
        label.draw(in: bounds.insetBy(dx: 5, dy: floor((bounds.height - label.size().height) / 2)))
    }
}

extension App.Source {
    /// Opaque fills preserve contrast over both the translucent sidebar and selection highlight.
    func badgeColors(dark: Bool) -> (foreground: NSColor, background: NSColor)? {
        func rgb(_ hex: Int) -> NSColor {
            NSColor(srgbRed: CGFloat(hex >> 16) / 255, green: CGFloat((hex >> 8) & 255) / 255,
                    blue: CGFloat(hex & 255) / 255, alpha: 1)
        }
        switch self {
        case .homebrew: return dark ? (rgb(0xFFD699), rgb(0x50391F)) : (rgb(0x78440B), rgb(0xFFECCF))
        case .sparkle:  return dark ? (rgb(0xCDD6FF), rgb(0x333B61)) : (rgb(0x364889), rgb(0xE1E7FF))
        case .appStore: return dark ? (rgb(0xA1E8DF), rgb(0x164843)) : (rgb(0x125F59), rgb(0xD5F3EC))
        case .none:     return nil
        }
    }
}
