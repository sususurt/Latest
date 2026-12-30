import SwiftUI

func enhancedText(_ english: String, _ chinese: String) -> String {
    Locale.preferredLanguages.first?.hasPrefix("zh") == true ? chinese : english
}

struct AutomationSettings: View {
    @ObservedObject var model: Automation

    static func controller() -> NSViewController {
        NSHostingController(rootView: AutomationSettings(model: .shared))
    }

    private func time(_ date: Date?) -> String {
        date?.formatted(date: .abbreviated, time: .shortened) ?? "—"
    }

    var body: some View {
        Form {
            Section {
                Picker(enhancedText("Check for updates", "检查更新"), selection: $model.interval) {
                    Text(enhancedText("Manually", "手动")).tag(CheckInterval.manual)
                    Text(enhancedText("Hourly", "每小时")).tag(CheckInterval.hourly)
                    Text(enhancedText("Daily", "每天")).tag(CheckInterval.daily)
                    Text(enhancedText("Weekly", "每周")).tag(CheckInterval.weekly)
                }
                LabeledContent(enhancedText("Last check", "上次检查"), value: time(model.lastCheck))
                LabeledContent(enhancedText("Next check", "下次检查"), value: time(model.nextCheck))
                Toggle(enhancedText("Notify me about new versions", "发现新版本时通知我"), isOn: $model.notify)
                if model.notificationDenied {
                    Text(enhancedText("Allow Latest notifications in System Settings.", "请在系统设置中允许 Latest 通知。"))
                }
                Toggle(enhancedText("Keep Latest in the menu bar", "在菜单栏常驻"), isOn: $model.resident)
            } header: {
                Label(enhancedText("Schedule", "计划"), systemImage: "clock")
            } footer: {
                Text(enhancedText("Scheduled checks keep Latest running when the window closes. Quit stops checks.",
                                  "启用定时检查后，关闭窗口会保留后台进程。退出 Latest 后停止检查。"))
            }
            Section {
                Toggle(enhancedText("Install selected updates after scheduled checks", "定时检查后安装选定应用的更新"), isOn: $model.install)
                    .disabled(model.interval == .manual)
                if model.install && model.interval != .manual {
                    let choices = model.apps.filter(InstallationPolicy.supported)
                    if choices.isEmpty {
                        Text(enhancedText("No eligible apps yet. Run a check first.", "尚无可选应用，请先检查更新。"))
                    }
                    ForEach(choices, id: \.identifier) { app in
                        let key = InstallationPolicy.key(app)
                        Toggle(isOn: Binding(get: { model.selected.contains(key) }, set: { enabled in
                            if enabled { model.selected.insert(key) } else { model.selected.remove(key) }
                        })) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(app.name).lineLimit(1)
                                Text(app.fileURL.path)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                                    .truncationMode(.middle)
                            }
                            .help("\(app.name)\n\(app.fileURL.path)")
                        }
                    }
                }
            } header: {
                Label(enhancedText("Automatic installation", "自动安装"), systemImage: "arrow.down.circle")
            } footer: {
                Text(enhancedText("Only selected, closed Sparkle and Homebrew apps are eligible. Running, ignored and App Store apps are skipped.",
                                  "仅安装选中且已关闭的 Sparkle 和 Homebrew 应用。跳过运行中、已忽略和 App Store 应用。"))
            }
        }
        .formStyle(.grouped)
        .toggleStyle(.switch)
        .frame(width: 440, height: 505)
    }
}
