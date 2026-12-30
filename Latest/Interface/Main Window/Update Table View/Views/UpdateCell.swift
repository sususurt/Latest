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
	
	/// The app name, including any search highlights.
	@IBOutlet private weak var nameTextField: NSTextField!

	@IBOutlet private weak var currentVersionTextField: NSTextField!
	@IBOutlet private weak var informationStack: UpdateInfoStackView!
	
	/// The update source gives way to progress while installing.
	@IBOutlet private weak var statusField: SourceBadgeField!
	
	/// The button handling the update of the app.
	@IBOutlet private weak var updateButton: UpdateButton!
	
	/// Image view displaying a status indicator for the support status of the app.
	@IBOutlet private weak var supportStateImageView: NSImageView!
	
	
    /// Keep the separator aligned with the text and far edge, even without an action.
    var separatorSpan: NSRect {
        let info = convert(informationStack.bounds, from: informationStack)
        guard !updateButton.isHidden else { return info }
        return info.union(convert(updateButton.bounds, from: updateButton)).intersection(bounds)
    }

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
		nameTextField.toolTip = app.name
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

/// Keep the source with the app information, in the space left by the native action.
final class UpdateInfoStackView: NSStackView {
    @IBOutlet private weak var titleLine: NSStackView!
    @IBOutlet private weak var versionLine: NSStackView!
    @IBOutlet private weak var statusGroup: NSStackView!

    override func layout() {
        super.layout()
        guard let titleLine, let versionLine, let group = statusGroup, bounds.width > 0 else { return }
        let space = bounds.width - group.fittingSize.width
        // Fall back to a third line only when neither text fits beside the badge.
        let line = [titleLine, versionLine].first { row in
            guard let text = row.arrangedSubviews.first else { return false }
            return text.intrinsicContentSize.width + row.spacing <= space
        } ?? self
        guard !line.arrangedSubviews.contains(group) else { return }
        group.removeFromSuperview()
        line.addArrangedSubview(group)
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
        font = source == .none ? .systemFont(ofSize: 11) : badgeFont
        textColor = .secondaryLabelColor
        stringValue = value
        invalidateIntrinsicContentSize()
        needsDisplay = true
    }

    override var intrinsicContentSize: NSSize {
        guard source != .none else { return super.intrinsicContentSize }
        let text = (stringValue as NSString).size(withAttributes: [.font: badgeFont])
        return NSSize(width: ceil(text.width) + (isCompact ? 10 : 12),
                      height: ceil(text.height) + (isCompact ? 2 : 3))
    }

    private var isCompact: Bool { controlSize == .small }
    private var badgeFont: NSFont { .systemFont(ofSize: isCompact ? 9 : 10, weight: .medium) }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        needsDisplay = true
    }

    override func draw(_ dirtyRect: NSRect) {
        guard let colors = source.badgeColors(
            emphasized: cell?.backgroundStyle == .emphasized,
            increaseContrast: NSWorkspace.shared.accessibilityDisplayShouldIncreaseContrast
        ) else {
            super.draw(dirtyRect)
            return
        }

        // Exclude NSTextField's extra space for overhanging glyphs from the fill.
        let badge = alignmentRect(forFrame: bounds)
        let radius: CGFloat = isCompact ? 4 : 5
        colors.background.setFill()
        NSBezierPath(roundedRect: badge, xRadius: radius, yRadius: radius).fill()
        let style = NSMutableParagraphStyle()
        style.alignment = .center
        style.lineBreakMode = .byTruncatingTail
        let label = NSAttributedString(string: stringValue, attributes: [
            .font: badgeFont, .foregroundColor: colors.foreground, .paragraphStyle: style
        ])
        label.draw(in: badge.insetBy(dx: 3, dy: floor((badge.height - label.size().height) / 2)))
    }
}

extension App.Source {
    /// Resolve against the drawing appearance. A neutral, opaque base keeps selection
    /// and sidebar materials from changing the contrast of the source label.
    func badgeColors(emphasized: Bool, increaseContrast: Bool) -> (foreground: NSColor, background: NSColor)? {
        let tint: NSColor
        switch self {
        case .homebrew: tint = .systemOrange
        case .sparkle:  tint = .systemIndigo
        case .appStore: tint = .systemTeal
        case .none:     return nil
        }

        func opaque(_ color: NSColor) -> NSColor {
            (color.usingColorSpace(.sRGB) ?? color).withAlphaComponent(1)
        }
        let surface = opaque(.controlBackgroundColor)
        let ink = opaque(.labelColor)
        if emphasized {
            // On a highlighted row, avoid competing with the user's accent color.
            return (ink, surface.blended(withFraction: 0.24, of: opaque(.selectedContentBackgroundColor)) ?? surface)
        }

        let dark = NSAppearance.currentDrawing().bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
        let hue = opaque(tint)
        let fill = surface.blended(withFraction: dark ? 0.04 : 0.075, of: ink) ?? surface
        let text = surface.blended(withFraction: dark ? 0.72 : 0.78, of: ink) ?? ink
        return (increaseContrast ? ink : text.blended(withFraction: 0.14, of: hue) ?? text,
                fill.blended(withFraction: 0.075, of: hue) ?? fill)
    }
}
