//
//  UpdateScrubberItemView.swift
//  Latest
//
//  Created by Max Langer on 22.07.18.
//  Copyright © 2018 Max Langer. All rights reserved.
//

// Basically adapted from the NSTouchBar Catalog @ https://developer.apple.com/library/archive/samplecode/NSTouchBarCatalog/Introduction/Intro.html

import Cocoa

/// The scrubber item holds the application icon and name.
class UpdateItemView: NSScrubberItemView {

    let imageView = NSImageView()
    let textField = NSTextField(labelWithString: "")
    private static let iconSize: CGFloat = 20
    private static let inset: CGFloat = 8
    private static let spacing: CGFloat = 6
    private static let font = NSFont.systemFont(ofSize: NSFont.systemFontSize)

    static func width(for name: String) -> CGFloat {
        let text = (name as NSString).size(withAttributes: [.font: font])
        return ceil(text.width) + 2 * inset + iconSize + spacing
    }
    
    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        
        textField.font = Self.font
        self.textField.textColor = NSColor.white

        self.imageView.imageScaling = .scaleProportionallyDown

        self.setupLayout()
    }
    
    required init?(coder decoder: NSCoder) {
        super.init(coder: decoder)
    }
    
    private func setupLayout() {
        let stackView = NSStackView(views: [imageView, textField])
        stackView.translatesAutoresizingMaskIntoConstraints = false
        stackView.orientation = .horizontal
        stackView.spacing = Self.spacing
        stackView.alignment = .centerY
        
        self.addSubview(stackView)
        
        let constraints = [
            stackView.leadingAnchor.constraint(equalTo: leadingAnchor, constant: Self.inset),
            stackView.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -Self.inset),
            stackView.centerYAnchor.constraint(equalTo: centerYAnchor),
            imageView.widthAnchor.constraint(equalToConstant: Self.iconSize),
            imageView.heightAnchor.constraint(equalToConstant: Self.iconSize)
        ]
        
        NSLayoutConstraint.activate(constraints)
    }
    
    
}
