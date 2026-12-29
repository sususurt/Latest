//
//  UpdateTableView.swift
//  Latest
//
//  Created by Max Langer on 16.08.18.
//  Copyright © 2018 Max Langer. All rights reserved.
//

import Cocoa

/// Leave the section boundaries and both edges of the selection clear.
final class UpdateAppRowView: NSTableRowView {
    var hasFollowingApp = false { didSet { needsDisplay = true } }
    override var isSelected: Bool { didSet { needsDisplay = true } }
    override var isNextRowSelected: Bool { didSet { needsDisplay = true } }

    var showsSeparator: Bool { hasFollowingApp && !isSelected && !isNextRowSelected }

    override func drawBackground(in dirtyRect: NSRect) {
        super.drawBackground(in: dirtyRect)
        guard showsSeparator, numberOfColumns > 0, let cell = view(atColumn: 0) as? UpdateCell else { return }
        let span = convert(cell.separatorSpan, from: cell)
        let pixel = 1 / (window?.backingScaleFactor ?? 1)
        NSColor.separatorColor.setFill()
        NSRect(x: span.minX, y: bounds.maxY - pixel, width: span.width, height: pixel).fill()
    }
}

/// The tableView behind the updates list
class UpdateTableView: NSTableView {

    /// Only the separator lines for populated rows will be drawn
    override func drawGrid(inClipRect clipRect: NSRect) {}
 
    override func menu(for event: NSEvent) -> NSMenu? {
        let clickedPoint = self.convert(event.locationInWindow, from: nil)
        let row = self.row(at: clickedPoint)

        if row < 0 || self.delegate?.tableView!(self, isGroupRow: row) ?? false {
            return nil
        }
        
        return super.menu(for: event)
    }
    
}
