//
//  ReleaseNotesContentViewController.swift
//  Latest
//
//  Created by Max Langer on 12.08.18.
//  Copyright © 2018 Max Langer. All rights reserved.
//

import Cocoa

fileprivate let ReleaseNotesTextParagraphCellIdentifier = NSUserInterfaceItemIdentifier(rawValue: "ReleaseNotesTextParagraphCellIdentifier")

/// The controller displaying the actual release notes
class ReleaseNotesTextViewController: NSViewController {

	/// The inset of the text
	let contentInset: CGFloat = 23
	
    /// The view displaying the release notes
    @IBOutlet var textView: NSTextView!
    
    override func viewDidLoad() {
        super.viewDidLoad()
        textView.enclosingScrollView?.automaticallyAdjustsContentInsets = false
        textView.textContainer?.widthTracksTextView = true
        if #available(macOS 26, *) {
            // WebKit imports both NSTextList metadata and literal tab-delimited markers.
            // Tell TextKit to use those markers instead of drawing a second set.
            textView.textContentStorage?.includesTextListMarkers = true
        }
    }

    /// Updates the view with the given release notes
    func set(_ string: NSAttributedString) {
        // Format the release notes
        let text = self.format(string)
        
        self.textView.textStorage?.setAttributedString(text)
    }
    
    /// Keep the same content just below the header when its height changes.
    func updateInsets(with inset: CGFloat) {
        let top = inset + contentInset
        guard let scrollView = textView.enclosingScrollView, scrollView.contentInsets.top != top else { return }
        let offset = scrollView.contentView.bounds.minY + scrollView.contentInsets.top
        scrollView.contentInsets = NSEdgeInsetsMake(top, contentInset, contentInset, contentInset)
        scrollView.scrollerInsets = NSEdgeInsetsMake(-contentInset, -contentInset, -contentInset, -contentInset)
        textView.scroll(CGPoint(x: 0, y: offset - top))
    }
    
    // MARK: - Private Methods
    
    /**
     This method modifies the release notes to make them look uniform.
     All custom fonts and font sizes are removed for a more unified look. Specific styles like bold or italic parts as well as links are preserved.
     - parameter attributedString: The string to be formatted
     - returns: The formatted string
     */
    private func format(_ attributedString: NSAttributedString) -> NSAttributedString {
        let string = NSMutableAttributedString(attributedString: attributedString)
        let textRange = NSMakeRange(0, attributedString.length)
        let defaultFont = NSFont.systemFont(ofSize: 14)
        
        // Fix foreground color
        string.removeAttribute(.foregroundColor, range: textRange)
        string.addAttribute(.foregroundColor, value: NSColor.labelColor, range: textRange)
		
		// Remove background color
		string.removeAttribute(.backgroundColor, range: textRange)
        
		// Remove shadows
		string.removeAttribute(.shadow, range: textRange)
		
        // Reset font
        string.removeAttribute(.font, range: textRange)
        string.addAttribute(.font, value: defaultFont, range: textRange)
        
        // Copy traits like italic and bold
        attributedString.enumerateAttribute(NSAttributedString.Key.font, in: textRange, options: .reverse) { (fontObject, range, stopPointer) in
            guard let font = fontObject as? NSFont else { return }
            
            let traits = font.fontDescriptor.symbolicTraits
            let fontDescriptor = defaultFont.fontDescriptor.withSymbolicTraits(traits)
			if let font = NSFont(descriptor: fontDescriptor, size: defaultFont.pointSize) {
				string.addAttribute(.font, value: font, range: range)
			}
        }
        
        // Preserve WebKit’s tab stops and hanging indents while separating adjacent items.
        attributedString.enumerateAttribute(.paragraphStyle, in: textRange) { value, range, _ in
            guard let style = value as? NSParagraphStyle, !style.textLists.isEmpty,
                  let list = style.mutableCopy() as? NSMutableParagraphStyle else { return }
            list.paragraphSpacing = max(6, style.paragraphSpacing)
            list.lineSpacing = max(1, style.lineSpacing)
            string.addAttribute(.paragraphStyle, value: list, range: range)
        }

        // Trim blank lines only. Tabs on the first content line align list markers.
        let text = string.string as NSString
        let first = text.rangeOfCharacter(from: CharacterSet.whitespacesAndNewlines.inverted)
        if first.location != NSNotFound, first.location > 0 {
            let start = text.lineRange(for: first).location
            string.deleteCharacters(in: NSRange(location: 0, length: start))
        }
        return string
    }
    
}

extension ReleaseNotesTextViewController: ReleaseNotesContentProtocol {
    
    typealias ReleaseNotesContentController = ReleaseNotesTextViewController
    
    static var StoryboardIdentifier: String {
        return "ReleaseNotesTextViewControllerIdentifier"
    }
    
}
