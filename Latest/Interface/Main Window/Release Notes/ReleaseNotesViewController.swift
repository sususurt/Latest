//
//  UpdateDetailsViewController.swift
//  Latest
//
//  Created by Max Langer on 26.02.17.
//  Copyright © 2017 Max Langer. All rights reserved.
//

import Cocoa
import SwiftUI

/// The container for release notes content
fileprivate enum ReleaseNotesContent {
	
	/// The possible values when loading release notes content
	enum ContentType {
		
		/// The release notes view should display a loading indicator.
		case loading
		
		/// The release notes should display an error.
		case error
		
		/// Release notes contents should be displayed.
		case text
		
		/// Whether the currently displayed content is scrollable.
		var isScrollable: Bool {
			switch self {
				case .loading, .error:
					return false
					
				case .text:
					return true
			}
		}
	}
    
    /// The loading screen, presenting an activity indicator
    case loading(ReleaseNotesLoadingViewController?)
    
    /// The error screen, explaining what went wrong
    case error(ReleaseNotesErrorViewController?)
    
    /// The actual content
    case text(ReleaseNotesTextViewController?)
    
	/// Exposes the view controller holding the release notes, if available.
    var textController: ReleaseNotesTextViewController? {
        switch self {
        case .text(let controller):
            return controller
        default:
            return nil
        }
    }
    
	/// Exposes the view controller indicating a loading action, if available.
	var loadingController: ReleaseNotesLoadingViewController? {
        switch self {
        case .loading(let controller):
            return controller
        default:
            return nil
        }
	}
	
	/// Exposes the view controller holding an error, if available.
    var errorController: ReleaseNotesErrorViewController? {
        switch self {
        case .error(let controller):
            return controller
        default:
            return nil
        }
    }
    
    /// Returns the current view controller
    var controller: NSViewController? {
        switch self {
        case .loading(let controller):
            return controller
        case .error(let controller):
            return controller
        case .text(let controller):
            return controller
        }
    }
}

/// Animate presentation layers only, so a new selection can immediately take over.
@MainActor
struct DetailTransition {
    private let direction: CGFloat
    private let reduceMotion: Bool

    init(from previous: Int?, to next: Int?, reduceMotion: Bool = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion) {
        self.reduceMotion = reduceMotion
        if !reduceMotion, let previous, let next, previous != next {
            direction = next > previous ? 1 : -1
        } else {
            direction = 0
        }
    }

    func crossfade(_ pane: NSView) {
        let transition = CATransition()
        transition.type = .fade
        transition.duration = reduceMotion ? 0.1 : 0.16
        transition.timingFunction = CAMediaTimingFunction(name: .easeOut)
        pane.layer?.add(transition, forKey: "Latest.detailFade")
    }

    func reveal(_ view: NSView, distance: CGFloat) {
        view.wantsLayer = true
        let fade = CABasicAnimation(keyPath: "opacity")
        fade.fromValue = 0
        fade.toValue = 1
        fade.duration = reduceMotion ? 0.1 : 0.18
        let entrance = CAAnimationGroup()
        entrance.duration = fade.duration
        var animations = [fade]
        if direction != 0 {
            let slide = CABasicAnimation(keyPath: "transform.translation.y")
            slide.isAdditive = true
            slide.fromValue = distance * direction * (view.superview?.isFlipped == true ? 1 : -1)
            slide.toValue = 0
            slide.duration = 0.24
            animations.append(slide)
            entrance.duration = slide.duration
        }
        entrance.animations = animations
        entrance.timingFunction = CAMediaTimingFunction(controlPoints: 0.22, 0.85, 0.32, 1)
        view.layer?.add(entrance, forKey: "Latest.detailEntrance")
    }
}

/**
 This is a super rudimentary implementation of an release notes viewer.
 It can open urls or display HTML strings right away.
 */
class ReleaseNotesViewController: NSViewController {
    
    @IBOutlet weak var appInfoBackgroundView: NSVisualEffectView!
    @IBOutlet weak var appInfoContentView: NSStackView!
    @IBOutlet private weak var metadataStack: NSStackView!
    @IBOutlet private weak var titleStack: NSStackView!
    @IBOutlet private weak var sourceStack: NSStackView!
    
    @IBOutlet weak var updateButton: UpdateButton!
	@IBOutlet weak var externalUpdateLabel: NSTextField!
    
    @IBOutlet weak var appNameTextField: NSTextField!
    @IBOutlet weak var appDateTextField: NSTextField!
    @IBOutlet private weak var sourceBadge: SourceBadgeField!
    @IBOutlet weak var appVersionTextField: NSTextField!
    @IBOutlet weak var appIconImageView: NSImageView!
	
	/// Button indicating the support state of a given app.
	@IBOutlet private weak var supportStateButton: NSButton!
	
	private let releaseNotesProvider = ReleaseNotesProvider()
	private var loadingTimer: Timer?
    
	/// The app currently presented
	private(set) var app: App? {
		didSet {
			// Forward app
			self.updateButton.app = self.app
		}
	}
    
    /// The current content presented on screen
    private var content: ReleaseNotesContent?
	weak var list: UpdateTableViewController?
	private var overview: NSHostingController<UpdateOverview>?
	private var headerTop: NSLayoutConstraint?
    private var versionWidth: CGFloat = 0
    private var dateWidth: CGFloat = 0

    // MARK: - View Lifecycle
    
    override func viewDidLoad() {
        super.viewDidLoad()
        view.wantsLayer = true
        appNameTextField.font = .systemFont(ofSize: 20, weight: .bold)
        appVersionTextField.font = .systemFont(ofSize: 13, weight: .medium)
        appDateTextField.font = .systemFont(ofSize: 12)
        externalUpdateLabel.maximumNumberOfLines = 2
        externalUpdateLabel.cell?.truncatesLastVisibleLine = true

        // The action can resize independently, after the parent view has finished laying out.
        metadataStack.postsFrameChangedNotifications = true
        NotificationCenter.default.addObserver(self, selector: #selector(fitHeaderText),
                                               name: NSView.frameDidChangeNotification, object: metadataStack)
    }

    override func viewWillAppear() {
        super.viewWillAppear()
        
		if headerTop == nil, let guide = view.window?.contentLayoutGuide as? NSLayoutGuide {
			headerTop = appInfoContentView.topAnchor.constraint(equalTo: guide.topAnchor, constant: 8)
			headerTop?.isActive = true
		}
		if app == nil { showOverview() }
	}

    override func viewDidLayout() {
        super.viewDidLayout()
        updateInsets()
    }

    @objc private func fitHeaderText() {
        guard let app else { return }
        let available = metadataStack.bounds.width
        if !supportStateButton.isHidden, let cell = supportStateButton.cell as? SupportStatusButtonCell {
            let fits = appNameTextField.intrinsicContentSize.width + titleStack.spacing + cell.expandedWidth <= available
            let position: NSControl.ImagePosition = fits ? .imageLeading : .imageOnly
            if supportStateButton.imagePosition != position {
                supportStateButton.imagePosition = position
            }
        }
        if let version = app.localizedVersionInformation {
            let text = available < versionWidth ? version.compact(includeNew: app.updateAvailable)
                                                : version.combined(includeNew: app.updateAvailable)
            if appVersionTextField.stringValue != text { appVersionTextField.stringValue = text }
        }
        if let date = app.latestUpdateDate {
            let badgeWidth = sourceBadge.isHidden ? 0 : sourceBadge.intrinsicContentSize.width + sourceStack.spacing
            let text = available < dateWidth + badgeWidth ? date.formatted(date: .numeric, time: .omitted)
                                                          : appDateFormatter.string(from: date)
            if appDateTextField.stringValue != text { appDateTextField.stringValue = text }
        }
    }

    // MARK: - Actions
    
    @objc func update(_ sender: NSButton) {
        self.app?.performUpdate()
    }
	
	@objc func cancelUpdate(_ sender: NSButton) {
		self.app?.cancelUpdate()
	}
    
    
    // MARK: - Display Methods
    
    /**
     Loads the content of the URL and displays them
     - parameter content: The content to be displayed
     */
	func display(releaseNotesFor app: App?) {
		guard let app = app else {
			self.showOverview()
			return
		}
		
        var entrance: DetailTransition?
        if self.app?.identifier != app.identifier {
            let previous = self.app.flatMap { list?.snapshot.index(of: $0) }
            entrance = DetailTransition(from: previous, to: list?.snapshot.index(of: app))
            entrance?.crossfade(view)
            appIconImageView.image = nil
            removeContent()
        }

		if overview != nil {
			overview?.view.removeFromSuperview()
			overview?.removeFromParent()
			overview = nil
		}
        self.display(app)
        entrance?.reveal(appInfoContentView, distance: 5)

		// Delay the loading screen to avoid flickering
		loadingTimer?.invalidate()
		loadingTimer = Timer.scheduledTimer(withTimeInterval: 0.2, repeats: false) { [weak self] _ in
			self?.loadContent(.loading)
		}
		releaseNotesProvider.releaseNotes(for: app) { [weak self] result in
			guard let self else { return }
			self.loadingTimer?.invalidate()

			switch result {
				case .success(let releaseNotes):
					self.update(with: releaseNotes)
				case .failure(let error):
					self.show(error)
			}

            // WebKit can refine the same document several times during a single request.
            if let body = self.content?.controller?.view {
                entrance?.reveal(body, distance: 9)
                entrance = nil
            }
		}
    }
	
    
    // MARK: - User Interface Stuff
	
	/// Date formatter used to display the apps update date.
	private lazy var appDateFormatter: DateFormatter = {
		let dateFormatter = DateFormatter()
		dateFormatter.dateStyle = .long
		dateFormatter.timeStyle = .none
		
		return dateFormatter
	}()
    
    private func display(_ app: App) {
		// Update header
        self.appInfoBackgroundView.isHidden = false
        self.app = app
        self.appNameTextField.stringValue = app.name
        
		// Version Information
		appVersionTextField.stringValue = app.localizedVersionInformation?.combined(includeNew: app.updateAvailable) ?? ""
		versionWidth = appVersionTextField.intrinsicContentSize.width
		appVersionTextField.isHidden = appVersionTextField.stringValue.isEmpty
		appVersionTextField.toolTip = appVersionTextField.stringValue
		appNameTextField.toolTip = app.name
		
		// Support state
		self.supportStateButton.isHidden = !(AppListSettings.shared.includeUnsupportedApps || AppListSettings.shared.includeAppsWithLimitedSupport)
		if !self.supportStateButton.isHidden {
			self.supportStateButton.title = app.source.supportState.compactLabel
			self.supportStateButton.image = app.source.supportState.statusImage
			self.supportStateButton.toolTip = app.source.supportState.label
			self.supportStateButton.setAccessibilityLabel(app.source.supportState.label)
		}
		
		// Icon
		IconCache.shared.icon(for: app) { [weak self] image in
			guard let self, self.app === app else { return }
			self.appIconImageView.image = image
		}
		
		sourceBadge.show(source: app.source)
		sourceBadge.isHidden = app.source == .none
		let date = app.latestUpdateDate.map(appDateFormatter.string(from:))
		appDateTextField.stringValue = date ?? ""
		dateWidth = appDateTextField.intrinsicContentSize.width
		appDateTextField.toolTip = date
		appDateTextField.isHidden = date == nil
		sourceStack.isHidden = sourceBadge.isHidden && appDateTextField.isHidden
		
		// Update Action
		if app.updateAvailable, let name = app.externalUpdaterName {
			externalUpdateLabel.stringValue = String(format: NSLocalizedString("ExternalUpdateActionWithAppName", comment: "An explanatory text indicating where the update will be performed. The placeholder will be filled with the name of the external updater (App Store, App Name). The text will appear below the Update button, so that it reads: \"Update in XY\""), name)
		} else {
			externalUpdateLabel.stringValue = ""
		}

		externalUpdateLabel.isHidden = externalUpdateLabel.stringValue.isEmpty
		externalUpdateLabel.toolTip = externalUpdateLabel.isHidden ? nil : externalUpdateLabel.stringValue
		fitHeaderText()
    }
	
	func showOverview() {
		guard isViewLoaded else { return }
		loadingTimer?.invalidate()
		releaseNotesProvider.cancel()
        if app != nil { DetailTransition(from: nil, to: nil).crossfade(view) }
		app = nil
		appInfoBackgroundView.isHidden = true
		removeContent()
		guard let list else { return }
		let snapshot = OverviewSnapshot(list: list.snapshot, checking: UpdateCheckCoordinator.shared.isChecking)
		if let overview {
			overview.rootView.presentation.update(snapshot)
			return
		}
		let page = UpdateOverview(presentation: OverviewPresentation(snapshot)) { [weak list] app in
			guard let list, let index = list.snapshot.index(of: app) else { return }
			list.selectApp(at: index)
		}
		let host = NSHostingController(rootView: page)
		host.sizingOptions = []
		overview = host
		addChild(host)
		let panel = host.view
		panel.translatesAutoresizingMaskIntoConstraints = false
		view.addSubview(panel)
		let guide = view.window?.contentLayoutGuide as? NSLayoutGuide
		NSLayoutConstraint.activate([
			panel.leadingAnchor.constraint(equalTo: view.leadingAnchor),
			panel.trailingAnchor.constraint(equalTo: view.trailingAnchor),
			panel.topAnchor.constraint(equalTo: guide?.topAnchor ?? view.topAnchor),
			panel.bottomAnchor.constraint(equalTo: view.bottomAnchor)
		])
	}

	private func removeContent() {
		content?.controller?.view.removeFromSuperview()
		content?.controller?.removeFromParent()
		content = nil
	}

	private func loadContent(_ type: ReleaseNotesContent.ContentType) {
		removeContent()
            
        self.initializeContent(of: type)
        
        guard let controller = self.content?.controller else { return }
        let view = controller.view
        
        self.addChild(controller)
        self.view.addSubview(view, positioned: .below, relativeTo: self.view.subviews.first)
        view.translatesAutoresizingMaskIntoConstraints = false
        
		let topAnchor = type.isScrollable || self.app == nil ? self.view.topAnchor : appInfoBackgroundView.bottomAnchor
		
        var constraints = [NSLayoutConstraint]()
        
        constraints.append(topAnchor.constraint(equalTo: view.topAnchor, constant: 0))
        constraints.append(self.view.bottomAnchor.constraint(equalTo: view.bottomAnchor, constant: 0))
        constraints.append(self.view.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 0))
        constraints.append(self.view.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: 0))
        
        NSLayoutConstraint.activate(constraints)
		
		self.updateInsets()
    }
        
    private func initializeContent(of type: ReleaseNotesContent.ContentType) {
        switch type {
        case .loading:
            let controller = ReleaseNotesLoadingViewController.fromStoryboard()
            self.content = .loading(controller)
        case .error:
            let controller = ReleaseNotesErrorViewController.fromStoryboard()
            self.content = .error(controller)
        case .text:
            let controller = ReleaseNotesTextViewController.fromStoryboard()
            self.content = .text(controller)
        }
    }
    
    /// This method unwraps the data into a string, that is then formatted and displayed.
	///
	/// - parameter data: The data to be displayed. It has to be some text or HTML, other types of data will result in an error message displayed to the user
    private func update(with string: NSAttributedString) {
        self.loadContent(.text)
        self.content?.textController?.set(string)
        self.updateInsets()
    }
    
    /// Updates the top inset of the release notes scrollView
    private func updateInsets() {
        let inset = self.appInfoBackgroundView.frame.size.height
        self.content?.textController?.updateInsets(with: inset)
    }
    
    /// Switches the content to error and displays the localized error
    private func show(_ error: Error) {
        self.loadContent(.error)
        self.content?.errorController?.show(error)
    }
	
	// MARK: - Navigation
	
	override func prepare(for segue: NSStoryboardSegue, sender: Any?) {
		switch segue.identifier {
		case "presentSupportStateInfo":
			guard let controller = segue.destinationController as? SupportStatusInfoViewController else { fatalError("Unknown controller for segue \(String(describing: segue.identifier))")}
			controller.app = self.app
		default:
			break
		}
	}
	    
}
