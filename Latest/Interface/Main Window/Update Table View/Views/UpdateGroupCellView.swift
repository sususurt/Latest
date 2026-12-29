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
	
	@IBOutlet private weak var countField: NSTextField!

	override func awakeFromNib() {
		super.awakeFromNib()
		if #available(macOS 26.0, *) {
			backgroundEffectView.isHidden = true
		}
		titleField.font = .systemFont(ofSize: NSFont.smallSystemFontSize, weight: .semibold)
		countField.font = .monospacedDigitSystemFont(ofSize: NSFont.smallSystemFontSize, weight: .regular)
	}

	var section: AppListSnapshot.Section? {
		didSet {
			titleField.stringValue = section?.title ?? ""
			countField.stringValue = section?.numberOfApps.formatted() ?? ""
		}
	}
}
