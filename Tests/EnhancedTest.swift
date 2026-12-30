import XCTest
import Combine
import class SwiftUI.NSHostingController
@testable import Latest

final class EnhancedTest: XCTestCase {
    func testVersionMetadataAndEmptyBuilds() {
        func v(_ s: String?) -> Version { Version(versionNumber: s, buildNumber: nil) }
        XCTAssertEqual(v(nil), v(nil))
        XCTAssertNotEqual(v(nil), v("1"))
        XCTAssertEqual(v("3.6.1000+next.05e2"), v("3.6.1000"))
        XCTAssertTrue(v("3.6.1001+test") > v("3.6.1000+test"))
        XCTAssertNotEqual(Version(versionNumber: nil, buildNumber: "1"), v(nil))
        XCTAssertTrue(Version(versionNumber: "1.0", buildNumber: "2") > Version(versionNumber: "1.0", buildNumber: "1"))
    }
}

extension EnhancedTest {
    func bundle(_ version: String = "1", id: String = "test.fixture", path: String = "/Applications/Fixture.app") -> App.Bundle {
        App.Bundle(version: Version(versionNumber: version, buildNumber: nil), name: "Fixture",
                   bundleIdentifier: id, fileURL: URL(fileURLWithPath: path), source: .sparkle)
    }

    func testCacheIsReadOnlyAndCorruptionIsNonfatal() throws {
        let cache = LaunchCache(url: URL.temporaryDirectory.appending(path: UUID().uuidString))
        defer { try? FileManager.default.removeItem(at: cache.url) }
        let b = bundle()
        cache.save([App(bundle: b, update: nil, isIgnored: false)])
        let store = AppDataStore()
        store.restoreIfEmpty(cache.read())
        XCTAssertEqual(store.snapshot().first?.bundleIdentifier, b.bundleIdentifier)
        XCTAssertTrue(store.updatableApps.isEmpty)
        try Data("invalid".utf8).write(to: cache.url)
        XCTAssertTrue(cache.read().isEmpty)
    }

    func testRescanRejectsObsoleteCompletionAndDeletedApps() {
        let store = AppDataStore()
        let first = bundle()
        let second = bundle("2")
        XCTAssertEqual(store.set(appBundles: [first]).count, 1)
        XCTAssertEqual(store.set(appBundles: [second]).count, 1)
        XCTAssertNil(store.set(nil, for: first))
        XCTAssertEqual(store.snapshot().first?.version.versionNumber, "2")
        _ = store.set(appBundles: [])
        XCTAssertNil(store.set(nil, for: second))
        XCTAssertTrue(store.snapshot().isEmpty)
    }
}

extension EnhancedTest {
    private func entry(token: String = "vendor-fixture", installer: Bool = false) throws -> UpdateRepository.Entry {
        let json = """
        {"token":"\(token)","version":"2","depends_on":{"macos":{">=":[""]}},
         "artifacts":[{"app":["Fixture.app"]},{"uninstall":[{"quit":"test.fixture"}]}\(installer ? ",{\"pkg\":[\"x.pkg\"]}" : "")]}
        """
        return try JSONDecoder().decode(UpdateRepository.Entry.self, from: Data(json.utf8))
    }

    func testCaskMatching() throws {
        let index = UpdateRepository.Index([try entry()])
        XCTAssertEqual(index.match(bundle(path: "/Applications/Renamed.app"))?.token, "vendor-fixture")
        XCTAssertNil(index.match(bundle(id: "org.other.app")))
        XCTAssertNil(UpdateRepository.Index([try entry(), try entry(token: "beta")]).match(bundle()))
        XCTAssertTrue(try entry(installer: true).containsInstaller)
        XCTAssertFalse(try entry().containsInstaller)
    }

    func testCaskOwnershipRequiresLinkToThisApp() throws {
        let fm = FileManager.default
        let root = URL.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? fm.removeItem(at: root) }
        let version = root.appending(path: "Caskroom/example/1")
        let bin = root.appending(path: "bin")
        let app = root.appending(path: "Example.app")
        for dir in [version, bin, app] { try fm.createDirectory(at: dir, withIntermediateDirectories: true) }
        try fm.createSymbolicLink(at: bin.appending(path: "brew"), withDestinationURL: URL(filePath: "/usr/bin/false"))
        XCTAssertTrue(ManagedCask.installed(prefixes: [root]).isEmpty)
        try fm.createSymbolicLink(at: version.appending(path: "Example.app"), withDestinationURL: app)
        let owner = ManagedCask.installed(prefixes: [root])[app.resolvingSymlinksInPath().path]
        XCTAssertEqual(owner?.arguments, ["upgrade", "--cask", "--greedy", "example"])
        for token in ["", "--help", "../app", "x\n", "a;b", "a b"] { XCTAssertFalse(ManagedCask.valid(token)) }
    }
}

extension EnhancedTest {
    func testSchedules() {
        let now = Date(timeIntervalSince1970: 100)
        XCTAssertNil(CheckInterval.manual.next(after: now))
        XCTAssertEqual(CheckInterval.hourly.next(after: now), now.addingTimeInterval(3600))
        XCTAssertEqual(CheckInterval.daily.next(after: now), now.addingTimeInterval(86400))
        XCTAssertEqual(CheckInterval.weekly.next(after: now), now.addingTimeInterval(604800))
    }

    func candidate(source: App.Source = .sparkle, ignored: Bool = false, appBundle: App.Bundle? = nil) -> App {
        let b = appBundle ?? bundle()
        let update = App.Update(app: b, remoteVersion: Version(versionNumber: "2", buildNumber: nil),
                                minimumOSVersion: nil, source: source, date: nil, releaseNotes: nil,
                                updateAction: .builtIn { _ in XCTFail("Must not launch an installer") })
        return App(bundle: b, update: .success(update), isIgnored: ignored)
    }

    func testInstallationIsOptInAndSkipsRunningAndIgnoredApps() {
        let app = candidate()
        let selection: Set<String> = [InstallationPolicy.key(app)]
        XCTAssertFalse(InstallationPolicy.eligible(app, selected: [], running: []))
        XCTAssertTrue(InstallationPolicy.eligible(app, selected: selection, running: []))
        XCTAssertFalse(InstallationPolicy.eligible(app, selected: selection, running: [app.bundleIdentifier]))
        XCTAssertFalse(InstallationPolicy.eligible(candidate(ignored: true), selected: selection, running: []))
        XCTAssertFalse(InstallationPolicy.supported(candidate(source: .appStore)))
        XCTAssertFalse(InstallationPolicy.eligible(candidate(source: .homebrew), selected: selection, running: []))
    }
}

extension EnhancedTest {
    func testGroupsAndFiltering() {
        let ready = candidate()
        let ignored = candidate(ignored: true)
        XCTAssertEqual(AppListSnapshot.Group(ready), .ready)
        XCTAssertEqual(AppListSnapshot.Group(ignored), .ignored)
        let snapshot = AppListSnapshot(withApps: [ready], filterQuery: "fIX")
        XCTAssertTrue(snapshot.isSectionHeader(at: 0))
        XCTAssertEqual(snapshot.app(at: 1)?.name, "Fixture")
        XCTAssertNil(snapshot.app(at: 2))
        XCTAssertTrue(AppListSnapshot(withApps: [ready], filterQuery: "absent").entries.isEmpty)
        XCTAssertEqual(AppListSnapshot.Group(App(bundle: bundle(), update: nil, isIgnored: false)), .installed)
    }
}

extension EnhancedTest {
    @MainActor
    func testProgressDoesNotOverwriteExtracting() {
        let operation = SparkleUpdateOperation(bundleIdentifier: "test.fixture", appIdentifier: bundle().identifier)
        operation.showDownloadDidReceiveExpectedContentLength(1000)
        operation.showDownloadDidReceiveData(ofLength: 500)
        operation.showDownloadDidStartExtractingUpdate()
        let observed = expectation(description: "Delayed progress discarded")
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
            if case .extracting = operation.progressState {} else { XCTFail("Stale download state") }
            observed.fulfill()
        }
        wait(for: [observed], timeout: 3)
    }

    @MainActor
    func testAutomationSettingsCanRender() {
        let controller = AutomationSettings.controller()
        controller.view.layoutSubtreeIfNeeded()
        XCTAssertGreaterThan(controller.view.fittingSize.width, 300)
    }

    func testDirectoryMonitorSkipsUnavailableRoots() {
        let root = URL.temporaryDirectory.appending(path: UUID().uuidString)
        XCTAssertNil(AppDirectory(url: root, queue: .main, onChange: { XCTFail("Unexpected event") }))
    }
}

extension EnhancedTest {
    @MainActor
    func testRefreshShowsProgressInPlaceAcrossRepeatedChecks() throws {
        let controller = MainWindowController(window: nil)
        let toolbar = NSToolbar(identifier: "EnhancedTest")
        let items = controller.toolbarDefaultItemIdentifiers(toolbar).compactMap {
            controller.toolbar(toolbar, itemForItemIdentifier: $0, willBeInsertedIntoToolbar: true)
        }
        XCTAssertEqual(items.count, 5)
        XCTAssertEqual(items.first?.action, #selector(MainWindowController.showOverview))
        XCTAssertTrue(items[1] is NSMenuToolbarItem)
        XCTAssertEqual(items[2].action, #selector(MainWindowController.reload(_:)))
        XCTAssertEqual(items[3].action, #selector(MainWindowController.updateAll(_:)))
        XCTAssertEqual(items.last?.action, #selector(MainWindowController.showPreferences))
        let refresh = try XCTUnwrap(items[2] as? RefreshToolbarItem)
        let button = try XCTUnwrap(refresh.view as? NSButton)
        let indicator = try XCTUnwrap(button.subviews.compactMap { $0 as? NSProgressIndicator }.first)
        let size = button.fittingSize
        XCTAssertNotNil(button.image)
        XCTAssertGreaterThan(size.width, 16)
        if #available(macOS 26, *) { XCTAssertGreaterThanOrEqual(size.width, 36) }
        XCTAssertTrue(indicator.isHidden)
        for count in [3, 0, 1] {
            refresh.start()
            XCTAssertFalse(button.isEnabled)
            XCTAssertEqual(button.imagePosition, .noImage)
            XCTAssertEqual(button.fittingSize, size)
            XCTAssertEqual(button.accessibilityLabel(), RefreshToolbarItem.checkingLabel)
            XCTAssertFalse(indicator.isHidden)
            XCTAssertTrue(indicator.isIndeterminate)
            refresh.setAppCount(count)
            XCTAssertEqual(indicator.isIndeterminate, count == 0)
            if count > 0 {
                XCTAssertEqual(indicator.doubleValue, 0)
                XCTAssertEqual(indicator.maxValue, Double(count))
                for step in 1...count {
                    refresh.advance()
                    if count == 3 && step == 1 {
                        XCTAssertEqual(button.accessibilityValue() as? String, 0.33.formatted(.percent))
                    }
                }
                XCTAssertEqual(indicator.doubleValue, Double(count))
            }
            refresh.stop()
            XCTAssertTrue(indicator.isHidden)
            XCTAssertEqual(button.imagePosition, .imageOnly)
            XCTAssertTrue(button.isEnabled)
            XCTAssertEqual(button.accessibilityLabel(), refresh.label)
            XCTAssertTrue(refresh.view === button)
        }
    }

    @MainActor
    func testSearchEmptyStateClearsSelectionPromptAndResets() throws {
        let storyboard = NSStoryboard(name: "Main", bundle: .main)
        let previousWindow = Automation.shared.window
        let previousDelegate = UpdateCheckCoordinator.shared.progressDelegate
        defer {
            Automation.shared.window = previousWindow
            UpdateCheckCoordinator.shared.progressDelegate = previousDelegate
        }
        let controller = try XCTUnwrap(storyboard.instantiateInitialController() as? MainWindowController)
        let list = controller.listViewController
        _ = list.view
        let detail = controller.releaseNotesViewController
        _ = detail.view
        list.snapshot = AppListSnapshot(withApps: [], filterQuery: "missing")
        list.selectApp(at: nil)
        XCTAssertFalse(list.placeholderLabel.isHidden)
        XCTAssertEqual(list.placeholderLabel.stringValue, enhancedText("No Matching Apps", "没有匹配的应用"))
        let host = try XCTUnwrap(detail.children.first as? NSHostingController<UpdateOverview>)
        let presentation = host.rootView.presentation
        XCTAssertEqual(presentation.snapshot.state, .search)
        XCTAssertTrue(presentation.snapshot.items.isEmpty)
        list.snapshot = AppListSnapshot(withApps: [candidate()], filterQuery: nil)
        list.selectApp(at: nil)
        XCTAssertTrue(list.placeholderLabel.isHidden)
        XCTAssertFalse(list.tableView.isHidden)
        XCTAssertEqual(detail.children.count, 1)
        XCTAssertTrue(host.rootView.presentation === presentation)
        XCTAssertEqual(presentation.snapshot.state, .available)
    }

    @MainActor
    func testReleaseNotesTrimLeadingBlankLinesAndKeepLinks() throws {
        let controller = try XCTUnwrap(ReleaseNotesTextViewController.fromStoryboard())
        _ = controller.view
        let link = try XCTUnwrap(URL(string: "https://example.org"))
        controller.set(NSAttributedString(string: "\n \nRelease notes", attributes: [.link: link]))
        XCTAssertEqual(controller.textView.string, "Release notes")
        XCTAssertEqual(controller.textView.textStorage?.attribute(.link, at: 0, effectiveRange: nil) as? URL, link)
    }

    @MainActor
    func testReleaseNotesKeepReadingPositionWhenHeaderHeightChanges() throws {
        let controller = try XCTUnwrap(ReleaseNotesTextViewController.fromStoryboard())
        let scroll = try XCTUnwrap(controller.view as? NSScrollView)
        controller.set(NSAttributedString(string: String(repeating: "Release notes\n", count: 100)))
        controller.updateInsets(with: 140)
        scroll.layoutSubtreeIfNeeded()
        XCTAssertEqual(scroll.contentView.bounds.minY, -scroll.contentInsets.top, accuracy: 1)

        controller.textView.scroll(NSPoint(x: 0, y: 120))
        let offset = scroll.contentView.bounds.minY + scroll.contentInsets.top
        XCTAssertGreaterThan(offset, 0)
        for height: CGFloat in [140, 160, 130] {
            controller.updateInsets(with: height)
            scroll.layoutSubtreeIfNeeded()
            XCTAssertEqual(scroll.contentInsets.top, height + controller.contentInset)
            XCTAssertEqual(scroll.contentView.bounds.minY + scroll.contentInsets.top, offset, accuracy: 1)
        }
    }
}

extension EnhancedTest {
    @MainActor
    func testOrderedAndNestedBulletMarkersAreRenderedOnce() throws {
        let controller = try XCTUnwrap(ReleaseNotesTextViewController.fromStoryboard())
        _ = controller.view
        let html = """
        <ol><li>First</li><li>Second<ul><li>Nested</li></ul></li></ol>
        <ul><li>One</li><li>Two</li></ul>
        """
        let done = expectation(description: "Imported ordered and unordered lists")
        ReleaseNotesConverter.convert(html: html) { result in
            defer { done.fulfill() }
            guard case .success(let notes) = result else { return XCTFail("Expected HTML notes") }
            controller.set(notes)
            let view = controller.textView!
            // A leading tab positions the first marker, even when a list opens the document.
            XCTAssertEqual(view.string, notes.string)
            XCTAssertTrue(view.string.hasPrefix("\t1\tFirst\n\t2\tSecond\n"))
            XCTAssertTrue(view.string.contains("\t•\tOne\n\t•\tTwo"))
            let nested = (view.string as NSString).range(of: "Nested")
            guard nested.location != NSNotFound else { return XCTFail("Nested item missing") }
            let style = view.textStorage?.attribute(.paragraphStyle, at: nested.location,
                                                     effectiveRange: nil) as? NSParagraphStyle
            XCTAssertEqual(style?.textLists.count, 2)
            XCTAssertGreaterThanOrEqual(style?.paragraphSpacing ?? 0, 6)
            if #available(macOS 26, *) {
                XCTAssertEqual(view.textContentStorage?.includesTextListMarkers, true)
            }
        }
        wait(for: [done], timeout: 10)
    }

    @MainActor
    func testNotesPreserveLiteralNumbersAndIndentedText() throws {
        let controller = try XCTUnwrap(ReleaseNotesTextViewController.fromStoryboard())
        _ = controller.view
        let body = "\t1.0.7\n1 1 is a pair\n• • literal symbols\n  indented"
        controller.set(NSAttributedString(string: "\n  \n" + body))
        XCTAssertEqual(controller.textView.string, body)
    }

    @MainActor
    func testGroupHeaderLaysOutCountSeparatelyAndUpdatesOnReuse() throws {
        let storyboard = NSStoryboard(name: "Main", bundle: .main)
        let previousWindow = Automation.shared.window
        let previousDelegate = UpdateCheckCoordinator.shared.progressDelegate
        defer {
            Automation.shared.window = previousWindow
            UpdateCheckCoordinator.shared.progressDelegate = previousDelegate
        }
        let window = try XCTUnwrap(storyboard.instantiateInitialController() as? MainWindowController)
        let list = window.listViewController
        _ = list.view
        let cell = try XCTUnwrap(list.tableView.makeView(
            withIdentifier: NSUserInterfaceItemIdentifier("MLMUpdateCellSectionIdentifier"),
            owner: list) as? UpdateGroupCellView)
        cell.section = .init(title: "Installed", shortTitle: "Installed", numberOfApps: 20)
        cell.setFrameSize(NSSize(width: 300, height: cell.fittingSize.height))
        cell.layoutSubtreeIfNeeded()
        let labels = cell.subviews.compactMap { $0 as? NSTextField }
        let title = try XCTUnwrap(labels.first { $0.stringValue == "Installed" })
        let count = try XCTUnwrap(labels.first { $0.stringValue == 20.formatted() })
        XCTAssertGreaterThanOrEqual(cell.fittingSize.height, 32)
        XCTAssertFalse(title.frame.intersects(count.frame))
        XCTAssertEqual(title.frame.midY, count.frame.midY, accuracy: 2)
        cell.section = .init(title: "更新", shortTitle: "更新", numberOfApps: 1)
        XCTAssertEqual(title.stringValue, "更新")
        XCTAssertEqual(count.stringValue, 1.formatted())
    }
}

extension EnhancedTest {
    func testOverviewMotionAcrossRepeatedRefreshesAndPartialResults() {
        let app = App(bundle: bundle(), update: nil, isIgnored: false)
        let list = AppListSnapshot(withApps: [app], filterQuery: nil)
        let current = OverviewSnapshot(list: list, checking: false)
        let checking = OverviewSnapshot(list: list, checking: true)
        let presentation = OverviewPresentation(current)
        XCTAssertEqual(presentation.iconMotion(reduceMotion: false), .still)

        var states: [OverviewSnapshot.State] = []
        let observation = presentation.$snapshot.sink { states.append($0.state) }
        defer { observation.cancel() }
        for _ in 0..<2 {
            presentation.update(checking)
            presentation.update(checking)
            XCTAssertEqual(presentation.iconMotion(reduceMotion: false), .rotate)
            XCTAssertEqual(presentation.iconMotion(reduceMotion: true), .still)
            presentation.update(current)
            XCTAssertEqual(presentation.iconMotion(reduceMotion: false), .drawCheck)
            XCTAssertEqual(presentation.iconMotion(reduceMotion: true), .still)
        }
        XCTAssertEqual(states, [.current, .checking, .current, .checking, .current])
    }

    func testOverviewSkipsSuccessForOtherResultsAndSearch() {
        let failed = App(bundle: bundle(), update: .failure(URLError(.timedOut)), isIgnored: false)
        let app = App(bundle: bundle(), update: nil, isIgnored: false)
        let list = AppListSnapshot(withApps: [app], filterQuery: nil)
        let checking = OverviewSnapshot(list: list, checking: true)
        let presentation = OverviewPresentation(checking)
        for result in [AppListSnapshot(withApps: [candidate()], filterQuery: nil),
                       AppListSnapshot(withApps: [failed], filterQuery: nil),
                       AppListSnapshot(withApps: [], filterQuery: nil),
                       AppListSnapshot(withApps: [app], filterQuery: "Fixture")] {
            presentation.update(checking)
            presentation.update(OverviewSnapshot(list: result, checking: result.filterQuery != nil))
            XCTAssertEqual(presentation.iconMotion(reduceMotion: false), .still)
            presentation.update(OverviewSnapshot(list: list, checking: false))
            XCTAssertEqual(presentation.iconMotion(reduceMotion: false), .still)
        }
    }

    func testOverviewPrioritizesUpdatesAndRespectsSearch() {
        let update = candidate()
        let list = AppListSnapshot(withApps: [update], filterQuery: nil)
        XCTAssertEqual(OverviewSnapshot(list: list, checking: true).state, .checking)
        let result = OverviewSnapshot(list: list, checking: false)
        XCTAssertEqual(result.state, .available)
        XCTAssertEqual(result.items.first?.identifier, update.identifier)
        XCTAssertEqual(update.localizedVersionInformation?.compact(includeNew: true), "1 → 2")
        let filtered = AppListSnapshot(withApps: [update], filterQuery: "Other")
        XCTAssertEqual(OverviewSnapshot(list: filtered, checking: false).state, .search)
        XCTAssertTrue(OverviewSnapshot(list: filtered, checking: false).items.isEmpty)
        let failure = App(bundle: bundle(), update: .failure(URLError(.timedOut)), isIgnored: false)
        let failed = AppListSnapshot(withApps: [failure], filterQuery: nil)
        XCTAssertEqual(OverviewSnapshot(list: failed, checking: false).state, .attention)
        let empty = AppListSnapshot(withApps: [], filterQuery: nil)
        XCTAssertEqual(OverviewSnapshot(list: empty, checking: false).state, .empty)
    }

    @MainActor
    func testListMenuKeepsBothSortOrdersAndVisibilityToggles() {
        let controller = MainWindowController(window: nil)
        let menu = controller.listOptionsMenu
        for _ in 0..<2 {
            controller.menuNeedsUpdate(menu)
            let sorts = menu.items.compactMap { $0.representedObject as? AppListSettings.SortOptions }
            XCTAssertEqual(sorts, [.updateDate, .name])
            XCTAssertEqual(menu.items.filter { $0.action == #selector(controller.toggleShowInstalledUpdates(_:)) }.count, 1)
            XCTAssertEqual(menu.items.filter { $0.action == #selector(controller.toggleShowIgnoredUpdates(_:)) }.count, 1)
        }
    }

    @MainActor
    func testUnifiedSettingsHaveThreeDistinctPanes() throws {
        let storyboard = NSStoryboard(name: "Main", bundle: .main)
        let window = try XCTUnwrap(storyboard.instantiateController(withIdentifier: "SettingsWindow") as? NSWindowController)
        let tabs = try XCTUnwrap(window.window?.contentViewController as? SettingsTabViewController)
        _ = tabs.view
        XCTAssertEqual(tabs.tabViewItems.count, 3)
        XCTAssertTrue(tabs.tabViewItems.first?.viewController is GeneralSettingsViewController)
        XCTAssertTrue(tabs.tabViewItems.last?.viewController is NSHostingController<AutomationSettings>)
    }
}

extension EnhancedTest {
    @MainActor
    func testSourceBadgesKeepTextContrastInBothAppearances() throws {
        func luminance(_ color: NSColor) throws -> CGFloat {
            let rgb = try XCTUnwrap(color.usingColorSpace(.sRGB))
            func linear(_ c: CGFloat) -> CGFloat {
                c <= 0.04045 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4)
            }
            return 0.2126 * linear(rgb.redComponent) + 0.7152 * linear(rgb.greenComponent)
                + 0.0722 * linear(rgb.blueComponent)
        }

        for name in [NSAppearance.Name.aqua, .darkAqua] {
            let appearance = try XCTUnwrap(NSAppearance(named: name))
            XCTAssertNil(App.Source.none.badgeColors(emphasized: false, increaseContrast: false))
            for source in [App.Source.homebrew, .sparkle, .appStore] {
                for (selected, increased) in [(false, false), (true, false), (false, true), (true, true)] {
                    var pair: (foreground: NSColor, background: NSColor)?
                    appearance.performAsCurrentDrawingAppearance {
                        pair = source.badgeColors(emphasized: selected, increaseContrast: increased)
                    }
                    let colors = try XCTUnwrap(pair)
                    XCTAssertEqual(colors.background.alphaComponent, 1)
                    let foreground = try luminance(colors.foreground)
                    let background = try luminance(colors.background)
                    let contrast = (max(foreground, background) + 0.05) / (min(foreground, background) + 0.05)
                    XCTAssertGreaterThanOrEqual(contrast, increased ? 7 : 4.5, "\(source) \(name), selected=\(selected)")
                }
            }
        }
    }

    @MainActor
    func testSourceBadgeAndActionFitNarrowRowsAcrossReuse() throws {
        let storyboard = NSStoryboard(name: "Main", bundle: .main)
        let previousWindow = Automation.shared.window
        let previousDelegate = UpdateCheckCoordinator.shared.progressDelegate
        defer {
            Automation.shared.window = previousWindow
            UpdateCheckCoordinator.shared.progressDelegate = previousDelegate
        }
        let window = try XCTUnwrap(storyboard.instantiateInitialController() as? MainWindowController)
        let list = window.listViewController
        _ = list.view
        let cell = try XCTUnwrap(list.tableView.makeView(
            withIdentifier: NSUserInterfaceItemIdentifier("MLMUpdateCellIdentifier"), owner: list) as? UpdateCell)
        defer { cell.app = nil }
        func contents(of view: NSView) -> [NSView] {
            [view] + view.subviews.flatMap { contents(of: $0) }
        }
        func frame(_ view: NSView) -> NSRect {
            var rect = cell.convert(view.alignmentRect(forFrame: view.frame), from: view.superview)
            if cell.userInterfaceLayoutDirection == .rightToLeft {
                rect.origin.x = cell.bounds.width - rect.maxX
            }
            return rect
        }
        func layout(width: CGFloat) {
            cell.setFrameSize(NSSize(width: width, height: cell.bounds.height))
            cell.layoutSubtreeIfNeeded()
            cell.setFrameSize(NSSize(width: width, height: cell.fittingSize.height))
            cell.layoutSubtreeIfNeeded()
        }
        let controls = contents(of: cell)
        let badge = try XCTUnwrap(controls.compactMap { $0 as? SourceBadgeField }.first)
        let button = try XCTUnwrap(controls.compactMap { $0 as? UpdateButton }.first)
        let labels = controls.compactMap { $0 as? NSTextField }.filter { $0 !== badge }
        for appearance in [NSAppearance.Name.aqua, .darkAqua] {
            cell.appearance = NSAppearance(named: appearance)
            for source in [App.Source.appStore, .sparkle, .homebrew, .none] {
                cell.app = candidate(source: source)
                layout(width: 268)
                cell.backgroundStyle = .emphasized
                XCTAssertEqual(badge.cell?.backgroundStyle, .emphasized)
                cell.backgroundStyle = .normal
                XCTAssertEqual(badge.cell?.backgroundStyle, .normal)
                XCTAssertFalse(badge.allowsVibrancy)
                XCTAssertEqual(badge.source, source)
                XCTAssertEqual(badge.stringValue, source.sourceName ?? badge.toolTip)
                XCTAssertFalse(button.isHidden)
                XCTAssertEqual(frame(button).midY, cell.bounds.midY, accuracy: 1)
                XCTAssertTrue(cell.bounds.contains(frame(button)))
                XCTAssertGreaterThanOrEqual(frame(badge).width, badge.intrinsicContentSize.width - 1)
                if source != .none {
                    XCTAssertLessThanOrEqual(frame(badge).height, 15)
                }
                for field in labels + [badge] {
                    XCTAssertTrue(cell.bounds.contains(frame(field)))
                    XCTAssertGreaterThanOrEqual(frame(button).minX - frame(field).maxX, 8)
                }
                layout(width: 428)
                let name = try XCTUnwrap(labels.first { $0.stringValue == "Fixture" })
                XCTAssertEqual(frame(badge).midY, frame(name).midY, accuracy: 1)
                XCTAssertGreaterThanOrEqual(frame(badge).minX - frame(name).maxX, 5)
                badge.show(source: .none, fallback: "65%")
                layout(width: 268)
                XCTAssertEqual(badge.source, .none)
                XCTAssertEqual(badge.stringValue, "65%")
                XCTAssertFalse(frame(badge).intersects(frame(button)))
            }
        }

        let longName = "An unusually long application name for a narrow sidebar"
        let bundle = App.Bundle(version: Version(versionNumber: "1.9.1234567890", buildNumber: nil),
                                name: longName, bundleIdentifier: "test.long",
                                fileURL: URL(fileURLWithPath: "/Applications/Long.app"), source: .homebrew)
        cell.app = candidate(source: .homebrew, appBundle: bundle)
        cell.filterQuery = "long"
        let name = try XCTUnwrap(labels.first { $0.stringValue == longName })
        let version = try XCTUnwrap(labels.first { $0 !== name })
        for width: CGFloat in [268, 428, 268] {
            layout(width: width)
            for field in [name, version] {
                XCTAssertGreaterThanOrEqual(frame(field).height, field.intrinsicContentSize.height - 1)
                XCTAssertFalse(frame(field).intersects(frame(badge)))
            }
            XCTAssertFalse(frame(name).intersects(frame(version)))
            XCTAssertEqual(frame(button).midY, cell.bounds.midY, accuracy: 1)
            XCTAssertGreaterThanOrEqual(frame(button).minX - frame(badge).maxX, 8)
            if width == 428 {
                XCTAssertEqual(frame(badge).midY, frame(version).midY, accuracy: 1)
            }
        }
        cell.app = App(bundle: bundle, update: nil, isIgnored: false)
        layout(width: 268)
        XCTAssertTrue(button.isHidden)
        let inset = cell.userInterfaceLayoutDirection == .rightToLeft
            ? cell.separatorSpan.minX : cell.bounds.maxX - cell.separatorSpan.maxX
        XCTAssertEqual(inset, 10, accuracy: 1)
    }
}

extension EnhancedTest {
    @MainActor
    func testDetailButtonSwitchesBetweenOpenExternalAndBuiltInActions() throws {
        let previousWindow = Automation.shared.window
        let previousDelegate = UpdateCheckCoordinator.shared.progressDelegate
        defer {
            Automation.shared.window = previousWindow
            UpdateCheckCoordinator.shared.progressDelegate = previousDelegate
        }
        let storyboard = NSStoryboard(name: "Main", bundle: .main)
        let window = try XCTUnwrap(storyboard.instantiateInitialController() as? MainWindowController)
        let details = window.releaseNotesViewController
        _ = details.view
        let button = try XCTUnwrap(details.updateButton)
        defer { button.app = nil }

        let local = App(bundle: bundle(), update: nil, isIgnored: false)
        let open = NSLocalizedString("OpenAction", comment: "")
        let update = NSLocalizedString("UpdateAction", comment: "")
        button.app = local
        XCTAssertEqual(button.title, open)
        XCTAssertTrue(button.isBordered)
        XCTAssertEqual(button.bezelStyle, .push)
        XCTAssertNil(button.bezelColor)
        XCTAssertEqual(button.imagePosition, .imageTrailing)
        XCTAssertNotNil(button.image)
        XCTAssertTrue(button.target === button)
        XCTAssertEqual(button.action, #selector(UpdateButton.performAction(_:)))

        var externalOpened = false
        let external = App.Update(app: local.bundle, remoteVersion: Version(versionNumber: "2", buildNumber: nil),
                                  minimumOSVersion: nil, source: .appStore, date: nil, releaseNotes: nil,
                                  updateAction: .external(label: "App Store") { _ in externalOpened = true })
        button.app = candidate()
        XCTAssertEqual(button.title, update)
        XCTAssertNil(button.image)
        XCTAssertNotNil(button.bezelColor)
        button.app = App(bundle: local.bundle, update: .success(external), isIgnored: false)
        XCTAssertEqual(button.title, open)
        XCTAssertNotNil(button.image)
        XCTAssertNil(button.bezelColor)
        button.performClick(nil)
        XCTAssertTrue(externalOpened)
        button.app = candidate()
        XCTAssertEqual(button.title, update)
        XCTAssertNil(button.image)
        XCTAssertEqual(button.imagePosition, .noImage)
    }
}

extension EnhancedTest {
    @MainActor
    func testDetailMotionFollowsRowOrderAndRespectsReduceMotion() throws {
        let pane = NSView()
        let body = NSView()
        pane.wantsLayer = true
        pane.addSubview(body)
        let key = "Latest.detailEntrance"
        for (from, to, reduced, offset) in [(2, 5, false, -9), (5, 2, false, 9), (2, 5, true, 0)] {
            let motion = DetailTransition(from: from, to: to, reduceMotion: reduced)
            motion.reveal(body, distance: 9)
            let group = try XCTUnwrap(body.layer?.animation(forKey: key) as? CAAnimationGroup)
            let animations = try XCTUnwrap(group.animations as? [CABasicAnimation])
            XCTAssertEqual(animations.first?.keyPath, "opacity")
            XCTAssertEqual(animations.count, reduced ? 1 : 2)
            let slide = animations.first { $0.keyPath == "transform.translation.y" }
            XCTAssertEqual((slide?.fromValue as? NSNumber)?.intValue ?? 0, offset)
            XCTAssertEqual(body.alphaValue, 1)
            XCTAssertTrue(CATransform3DIsIdentity(try XCTUnwrap(body.layer?.transform)))
        }
    }

    @MainActor
    func testSwitchingDetailsAndSidebarSeparators() throws {
        let previousWindow = Automation.shared.window
        let previousDelegate = UpdateCheckCoordinator.shared.progressDelegate
        defer {
            Automation.shared.window = previousWindow
            UpdateCheckCoordinator.shared.progressDelegate = previousDelegate
        }
        let storyboard = NSStoryboard(name: "Main", bundle: .main)
        let window = try XCTUnwrap(storyboard.instantiateInitialController() as? MainWindowController)
        let list = window.listViewController
        let detail = window.releaseNotesViewController
        _ = list.view
        _ = detail.view
        let first = candidate()
        let second = candidate(appBundle: bundle(id: "test.second", path: "/Applications/Second.app"))
        list.snapshot = AppListSnapshot(withApps: [first, second], filterQuery: nil)
        list.tableView.reloadData()
        let a = try XCTUnwrap(list.snapshot.index(of: first))
        let b = try XCTUnwrap(list.snapshot.index(of: second))
        let row = try XCTUnwrap(list.tableView(list.tableView, rowViewForRow: min(a, b)) as? UpdateAppRowView)
        let last = try XCTUnwrap(list.tableView(list.tableView, rowViewForRow: max(a, b)) as? UpdateAppRowView)
        XCTAssertFalse(last.showsSeparator)
        XCTAssertTrue(row.showsSeparator)
        row.isNextRowSelected = true
        XCTAssertFalse(row.showsSeparator)
        row.isNextRowSelected = false
        row.isSelected = true
        XCTAssertFalse(row.showsSeparator)
        row.isSelected = false
        XCTAssertTrue(row.showsSeparator)

        let key = "Latest.detailEntrance"
        for index in [a, b, a] {
            list.selectApp(at: index)
            XCTAssertTrue(detail.app === list.snapshot.app(at: index))
            XCTAssertEqual(detail.children.count, 1)
            XCTAssertNotNil(detail.appInfoContentView.layer?.animation(forKey: key))
            XCTAssertNotNil(detail.children.first?.view.layer?.animation(forKey: key))
        }
        detail.appInfoContentView.layer?.removeAnimation(forKey: key)
        detail.display(releaseNotesFor: candidate())
        XCTAssertNil(detail.appInfoContentView.layer?.animation(forKey: key))
        XCTAssertNil(detail.children.first?.view.layer?.animation(forKey: key))
        list.selectApp(at: nil)
        XCTAssertNil(detail.app)
        XCTAssertEqual(detail.children.count, 1)
        XCTAssertTrue(detail.children.first is NSHostingController<UpdateOverview>)
    }
}
