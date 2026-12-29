import AppKit

@NSApplicationMain
class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        guard ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] == nil else { return }
        let automation = Automation.shared
        automation.start()
        if let menu = NSApp.mainMenu?.items.first?.submenu {
            menu.items.first(where: { $0.action == #selector(viewUpstream(_:)) })?.title = enhancedText("Upstream Releases…", "上游发行版…")
            let item = NSMenuItem(title: enhancedText("Automation…", "自动化…"),
                                  action: #selector(Automation.showSettings), keyEquivalent: ",")
            item.keyEquivalentModifierMask = [.command, .option]
            item.target = automation
            menu.insertItem(item, at: min(3, menu.items.count))
        }
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        !Automation.shared.keepRunning
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        Automation.shared.reopen()
        return false
    }

    @IBAction func openSettings(_ sender: Any?) {
        SettingsTabViewController.show(.general)
    }

    @IBAction func viewUpstream(_ sender: Any?) {
        NSWorkspace.shared.open(URL(string: "https://github.com/mangerlahn/Latest/releases")!)
    }
}
