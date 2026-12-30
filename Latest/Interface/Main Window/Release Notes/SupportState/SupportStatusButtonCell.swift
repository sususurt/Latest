//
//  SupportStatusButtonCell.swift
//  Latest
//
//  Created by Max Langer on 07.02.25.
//  Copyright © 2025 Max Langer. All rights reserved.
//

import AppKit

/// Cell for displaying the support status.
///
/// A custom cell is used to adjust the position of image and label within the button.
class SupportStatusButtonCell: NSButtonCell {
	
	private let spacing: CGFloat = 2
	private let imagePadding: CGFloat = 2
	private let titlePadding: CGFloat = 6
	
	private var imageWidth: CGFloat {
		guard let image else { return .zero }
		return image.size.width
	}
	
	/// Independent of the current presentation, so resizing can restore the label.
	var expandedWidth: CGFloat {
		ceil(imagePadding + imageWidth + spacing + attributedTitle.size().width + titlePadding)
	}
	
	override func drawImage(_ image: NSImage, withFrame frame: NSRect, in controlView: NSView) {
		let bounds = controlView.bounds
		let x = controlView.userInterfaceLayoutDirection == .rightToLeft
			? bounds.maxX - imagePadding - image.size.width : bounds.minX + imagePadding
		let origin = CGPoint(x: x, y: bounds.midY - image.size.height / 2)
		super.drawImage(image, withFrame: NSRect(origin: origin, size: image.size), in: controlView)
	}
	
	override func drawTitle(_ title: NSAttributedString, withFrame frame: NSRect, in controlView: NSView) -> NSRect {
		guard imagePosition != .imageOnly else { return .zero }
		let x = controlView.userInterfaceLayoutDirection == .rightToLeft
			? titlePadding : imagePadding + imageWidth + spacing
		let size = title.size()
		let origin = CGPoint(x: x, y: controlView.bounds.midY - size.height / 2)
		return super.drawTitle(title, withFrame: NSRect(origin: origin, size: size), in: controlView)
	}
	
	override var cellSize: NSSize {
		get {
			var size = super.cellSize
			size.width = imagePosition == .imageOnly ? imageWidth + 2 * imagePadding : expandedWidth
			return size
		}
		set {}
	}
}
