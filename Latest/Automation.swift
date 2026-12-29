import AppKit
import Combine
import UserNotifications

enum CheckInterval: Int, CaseIterable {
    case manual = 0, hourly = 1, daily = 24, weekly = 168

    func next(after date: Date) -> Date? {
        self == .manual ? nil : date.addingTimeInterval(Double(rawValue) * 3600)
    }
}

enum InstallationPolicy {
    static func key(_ app: App) -> String {
        [app.bundleIdentifier, app.source.rawValue, app.fileURL.path].joined(separator: "\n")
    }

    static func supported(_ app: App) -> Bool {
        !app.isIgnored && app.bundleIdentifier != Bundle.main.bundleIdentifier &&
        app.usesBuiltInUpdater && (app.source == .sparkle || app.source == .homebrew)
    }

    static func eligible(_ app: App, selected: Set<String>, running: Set<String>) -> Bool {
        supported(app) && app.updateAvailable && selected.contains(key(app)) &&
        !running.contains(app.bundleIdentifier) && !app.isUpdating
    }
}

final class Automation: NSObject, ObservableObject, NSMenuDelegate {
    static let shared = Automation()
    private let defaults = UserDefaults.standard
    private let checker = UpdateCheckCoordinator.shared
    private var timer: Timer?
    private var item: NSStatusItem?
    private var settings: NSWindowController?
    weak var window: NSWindow?
    @Published var interval = CheckInterval(rawValue: UserDefaults.standard.integer(forKey: "Enhanced.interval")) ?? .manual {
        didSet { defaults.set(interval.rawValue, forKey: "Enhanced.interval"); schedule() }
    }
    @Published var resident = UserDefaults.standard.bool(forKey: "Enhanced.resident") {
        didSet { defaults.set(resident, forKey: "Enhanced.resident"); configureItem() }
    }
    @Published var notify = UserDefaults.standard.bool(forKey: "Enhanced.notify") {
        didSet {
            defaults.set(notify, forKey: "Enhanced.notify")
            guard notify else { return }
            UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { allowed, _ in
                DispatchQueue.main.async {
                    if !allowed {
                        self.notify = false
                        self.notificationDenied = true
                    }
                }
            }
        }
    }
    @Published var notificationDenied = false
    @Published var install = UserDefaults.standard.bool(forKey: "Enhanced.install") {
        didSet { defaults.set(install, forKey: "Enhanced.install") }
    }
    @Published var selected = Set(UserDefaults.standard.stringArray(forKey: "Enhanced.selected") ?? []) {
        didSet { defaults.set(Array(selected), forKey: "Enhanced.selected") }
    }
    @Published private(set) var lastCheck = UserDefaults.standard.object(forKey: "Enhanced.last") as? Date
    @Published private(set) var apps: [App] = []
    private let started = Date()
    var nextCheck: Date? { interval.next(after: lastCheck ?? started) }
    var keepRunning: Bool { resident || interval != .manual }

    func start() {
        checker.onCompletion = { [weak self] trigger, apps in self?.finished(trigger, apps: apps) }
        checker.appProvider.addObserver(self) { [weak self] apps in
            self?.apps = apps.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
            self?.refreshBadge()
        }
        NSWorkspace.shared.notificationCenter.addObserver(self, selector: #selector(checkIfDue),
            name: NSWorkspace.didWakeNotification, object: nil)
        configureItem()
        schedule()
    }

    private func schedule() {
        timer?.invalidate()
        guard let nextCheck else { return }
        let timer = Timer(fire: max(nextCheck, Date().addingTimeInterval(2)), interval: 0, repeats: false) {
            [weak self] _ in self?.checkIfDue()
        }
        timer.tolerance = 60
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    @objc private func checkIfDue() {
        guard let nextCheck else { return }
        guard nextCheck <= Date() else { schedule(); return }
        guard !checker.isChecking, UpdateQueue.shared.operationCount == 0 else {
            timer?.invalidate()
            timer = Timer.scheduledTimer(withTimeInterval: 60, repeats: false) { [weak self] _ in self?.checkIfDue() }
            return
        }
        checker.run(.scheduled)
    }

    private func finished(_ trigger: UpdateCheckCoordinator.Trigger, apps: [App]) {
        guard trigger != .directory else { return }
        lastCheck = Date()
        defaults.set(lastCheck, forKey: "Enhanced.last")
        schedule()
        let updates = apps.filter { $0.updateAvailable && !$0.isIgnored }
        if notify { announce(updates) }
        // Never install on launch, manual refresh, or a filesystem event.
        guard trigger == .scheduled, install, interval != .manual else { return }
        let running = Set(NSWorkspace.shared.runningApplications.compactMap(\.bundleIdentifier))
        for app in updates where InstallationPolicy.eligible(app, selected: selected, running: running) {
            app.performUpdate(isBulkUpdate: true)
        }
    }

    private func announce(_ updates: [App]) {
        var seen = defaults.dictionary(forKey: "Enhanced.notified") as? [String: String] ?? [:]
        var names = [String]()
        for app in updates {
            let version = app.remoteVersion?.debugDescription ?? ""
            let key = InstallationPolicy.key(app)
            if seen[key] != version { names.append(app.name); seen[key] = version }
        }
        guard !names.isEmpty else { return }
        let content = UNMutableNotificationContent()
        content.title = "Latest · " + enhancedText("Updates available", "有可用更新")
        content.body = names.sorted().joined(separator: ", ")
        let request = UNNotificationRequest(identifier: "Latest.updates", content: content, trigger: nil)
        let recorded = seen
        UNUserNotificationCenter.current().add(request) { error in
            if error == nil { UserDefaults.standard.set(recorded, forKey: "Enhanced.notified") }
        }
    }

    private func configureItem() {
        if let item { NSStatusBar.system.removeStatusItem(item); self.item = nil }
        guard resident else { return }
        let status = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        status.button?.image = NSImage(systemSymbolName: "arrow.triangle.2.circlepath", accessibilityDescription: "Latest")
        status.button?.imagePosition = .imageLeading
        status.menu = NSMenu()
        status.menu?.delegate = self
        item = status
        refreshBadge()
    }

    private func refreshBadge() {
        let count = apps.filter { $0.updateAvailable && !$0.isIgnored }.count
        item?.button?.title = count > 0 ? " \(count)" : ""
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        menu.autoenablesItems = false
        func add(_ title: String, _ action: Selector?, enabled: Bool = true) {
            let entry = menu.addItem(withTitle: title, action: action, keyEquivalent: "")
            entry.target = self
            entry.isEnabled = enabled
        }
        add(enhancedText("Open Latest", "打开 Latest"), #selector(reopen))
        for app in apps where app.updateAvailable && !app.isIgnored {
            add(app.name + "  " + (app.remoteVersion?.versionNumber ?? ""), #selector(showApp(_:)))
            menu.items.last?.representedObject = app
        }
        menu.addItem(.separator())
        add(enhancedText("Check now", "立即检查"), #selector(checkNow), enabled: !checker.isChecking)
        add(enhancedText("Update all", "全部更新"), #selector(updateAll), enabled: !checker.appProvider.updatableApps.isEmpty)
        add(enhancedText("Automation…", "自动化…"), #selector(showSettings))
        menu.addItem(.separator())
        add(enhancedText("Quit Latest", "退出 Latest"), #selector(quit))
    }

    @objc func reopen() {
        window?.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }
    @objc private func showApp(_ sender: NSMenuItem) {
        reopen()
        guard let app = sender.representedObject as? App,
              let list = (window?.windowController as? MainWindowController)?.listViewController else { return }
        list.selectApp(at: list.snapshot.index(of: app))
    }
    @objc private func checkNow() { checker.run() }
    @objc private func updateAll() { (window?.windowController as? MainWindowController)?.updateAll(nil) }
    @objc private func quit() { NSApp.terminate(nil) }

    @objc func showSettings() {
        if settings == nil {
            let panel = NSWindow(contentViewController: AutomationSettings.controller())
            panel.title = enhancedText("Latest Enhanced · Automation", "Latest 增强版 · 自动化")
            panel.styleMask = [.titled, .closable, .miniaturizable]
            panel.isReleasedWhenClosed = false
            panel.center()
            settings = NSWindowController(window: panel)
        }
        settings?.showWindow(nil)
        NSApp.activate(ignoringOtherApps: true)
    }
}
