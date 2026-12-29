//
//  UpdateGroupCellView.swift
//  Latest
//
//  Created by Max Langer on 03.05.20.
//  Copyright © 2020 Max Langer. All rights reserved.
//

import Cocoa

/// The section header row of the update list.
class UpdateGroupCellView: NSTableCellView {

	/// The label holding the sections title.
	@IBOutlet private weak var titleField: NSTextField!

	/// The visual effect view behind the section header.
	@IBOutlet private weak var backgroundEffectView: NSVisualEffectView!
	
	/// The number formatter formatting the app counter
	private static let numberFormatter = NumberFormatter()

	override func awakeFromNib() {
		super.awakeFromNib()
		if #available(macOS 26.0, *) {
			backgroundEffectView.isHidden = true
		}
	}
	
	/// The section to be presented by this view.
	var section: AppListSnapshot.Section? {
		didSet {
			guard let section = self.section else { return }
			
            let count = Self.numberFormatter.string(from: section.numberOfApps as NSNumber) ?? "0"
            let title = NSMutableAttributedString(string: section.title, attributes: [
                .font: NSFont.systemFont(ofSize: 12, weight: .semibold),
                .foregroundColor: NSColor.secondaryLabelColor
            ])
            title.append(NSAttributedString(string: "   " + count, attributes: [
                .font: NSFont.monospacedDigitSystemFont(ofSize: 11, weight: .medium),
                .foregroundColor: NSColor.tertiaryLabelColor
            ]))
            titleField.attributedStringValue = title
        }
    }
}
