import SwiftUI

/// Uses the same visible apps and ordering rules as the sidebar.
/// Results for a filtered list must never stand in for the full check.
struct OverviewSnapshot {
    enum State: Hashable { case checking, available, attention, current, empty, search }
    let state: State
    let items: [App]

    init(list: AppListSnapshot, checking: Bool) {
        let visible = list.entries.compactMap { entry -> App? in
            if case .app(let app) = entry { return app }
            return nil
        }
        if list.filterQuery != nil {
            state = .search
            items = visible
            return
        }
        let updates = visible.filter { $0.updateAvailable && !$0.isIgnored }
        let failures = list.apps.filter { $0.supported && !$0.isIgnored && $0.error != nil }
        if checking {
            state = .checking
            items = []
        } else if !updates.isEmpty {
            state = .available
            items = updates
        } else if !failures.isEmpty {
            state = .attention
            items = visible.filter { $0.error != nil && !$0.isIgnored }
        } else if list.apps.isEmpty {
            state = .empty
            items = []
        } else {
            state = .current
            items = Array(visible.filter { !$0.isIgnored && $0.latestUpdateDate != nil }
                .sorted { $0.updateDate > $1.updateDate }.prefix(3))
        }
    }
}

/// Keep one view tree for the whole refresh. Individual scan results must not
/// reset the spinner or replay the completion animation.
final class OverviewPresentation: ObservableObject {
    @Published private(set) var snapshot: OverviewSnapshot
    private var justCompleted = false

    enum IconMotion { case still, rotate, drawCheck }

    func iconMotion(reduceMotion: Bool) -> IconMotion {
        if reduceMotion { return .still }
        if snapshot.state == .checking { return .rotate }
        return justCompleted ? .drawCheck : .still
    }

    init(_ snapshot: OverviewSnapshot) {
        self.snapshot = snapshot
    }

    func update(_ next: OverviewSnapshot) {
        if snapshot.state == .checking && next.state == .checking { return }
        if snapshot.state != next.state {
            justCompleted = snapshot.state == .checking && next.state == .current
        }
        snapshot = next
    }
}

struct UpdateOverview: View {
    @ObservedObject var presentation: OverviewPresentation
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let select: (App) -> Void

    // The two headlines sit at different heights. Let the outgoing text clear
    // before the incoming title and rows become fully visible.
    private var pageTransition: AnyTransition {
        if reduceMotion { return .opacity }
        return .asymmetric(
            insertion: .opacity.combined(with: .offset(y: 10))
                .animation(.easeOut(duration: 0.26).delay(0.09)),
            removal: .opacity.combined(with: .offset(y: -6))
                .animation(.easeInOut(duration: 0.17))
        )
    }

    var body: some View {
        let state = presentation.snapshot.state
        ZStack {
            OverviewPage(snapshot: presentation.snapshot,
                         motion: presentation.iconMotion(reduceMotion: reduceMotion), select: select)
                .id(state)
                .transition(pageTransition)
        }
        .animation(.easeInOut(duration: reduceMotion ? 0.15 : 0.35), value: state == .checking)
    }
}

private struct OverviewPage: View {
    @ObservedObject private var automation = Automation.shared
    let snapshot: OverviewSnapshot
    let motion: OverviewPresentation.IconMotion
    let select: (App) -> Void

    private var headline: (symbol: String, color: Color, text: String) {
        switch snapshot.state {
        case .checking: return ("arrow.triangle.2.circlepath", .accentColor, RefreshToolbarItem.checkingLabel)
        case .available: return ("arrow.down.circle.fill", .accentColor, enhancedText("Updates Available", "有可用更新"))
        case .attention: return ("exclamationmark.triangle.fill", .orange, enhancedText("Some Checks Failed", "部分应用检查失败"))
        case .current: return ("checkmark.seal.fill", .green, enhancedText("No Updates Available", "暂无可用更新"))
        case .empty: return ("folder", .secondary, enhancedText("No Apps Found", "未找到应用"))
        case .search:
            return ("magnifyingglass", .secondary, snapshot.items.isEmpty
                    ? enhancedText("Try Another Search", "试试其他关键词") : enhancedText("Search Results", "搜索结果"))
        }
    }

    private var sectionTitle: String {
        switch snapshot.state {
        case .current: return enhancedText("Recent Releases", "近期发布")
        case .attention: return enhancedText("Check Failed", "检查失败")
        case .search: return enhancedText("Matching Apps", "匹配的应用")
        default: return enhancedText("Available Updates", "可用更新")
        }
    }

    var body: some View {
        GeometryReader { proxy in
            let compact = proxy.size.height < 430
            ScrollView {
                VStack(spacing: compact ? 15 : 24) {
                    VStack(spacing: compact ? 5 : 8) {
                        statusIcon(size: compact ? 35 : 48)
                            .accessibilityHidden(true)
                        Text(headline.text).font(.title.bold())
                        if snapshot.state == .empty {
                            Button(enhancedText("Review Locations…", "检查扫描位置…")) {
                                SettingsTabViewController.show(.locations)
                            }
                        } else if snapshot.state == .attention && snapshot.items.isEmpty {
                            Text(enhancedText("Show installed apps to review failed checks.", "显示已安装应用以查看失败原因。"))
                                .foregroundStyle(.secondary)
                        } else if let date = automation.lastCheck, snapshot.state != .search {
                            Text(enhancedText("Last checked ", "上次检查 ") + date.formatted(.dateTime.month().day().hour().minute()))
                                .foregroundStyle(.secondary)
                        }
                    }
                    .multilineTextAlignment(.center)
                    if !snapshot.items.isEmpty {
                        VStack(alignment: .leading, spacing: 8) {
                            Text(sectionTitle).font(.headline).foregroundStyle(.secondary).padding(.horizontal, 4)
                            LazyVStack(spacing: 0) {
                                ForEach(snapshot.items, id: \.identifier) { app in
                                    OverviewRow(app: app, showDate: snapshot.state == .current) { select(app) }
                                    if app.identifier != snapshot.items.last?.identifier {
                                        Divider().padding(.leading, 58)
                                    }
                                }
                            }
                            .background(.quaternary.opacity(0.5), in: RoundedRectangle(cornerRadius: 14))
                            .clipShape(RoundedRectangle(cornerRadius: 14))
                        }
                    }
                    if snapshot.state != .search {
                        Button {
                            automation.showSettings()
                        } label: {
                            HStack(spacing: 5) {
                                Image(systemName: "clock")
                                if let date = automation.nextCheck {
                                    Text(enhancedText("Next check ", "下次检查 ") + date.formatted(.dateTime.month().day().hour().minute()))
                                } else {
                                    Text(enhancedText("Schedule Checks…", "设置定时检查…"))
                                }
                                Image(systemName: "chevron.forward").font(.caption2.bold())
                            }.font(.callout)
                        }
                        .buttonStyle(.link)
                    }
                }
                .frame(maxWidth: 460)
                .padding(.horizontal, proxy.size.width < 460 ? 18 : 28)
                .padding(.vertical, compact ? 12 : 22)
                .frame(maxWidth: .infinity, minHeight: proxy.size.height)
            }
        }
    }

    @ViewBuilder
    private func statusIcon(size: CGFloat) -> some View {
        let symbol = Image(systemName: headline.symbol)
            .font(.system(size: size, weight: .medium))
            .symbolRenderingMode(.hierarchical)
            .foregroundStyle(headline.color)
        switch motion {
        case .rotate: CheckingIcon(symbol: symbol)
        case .drawCheck: SuccessSeal(size: size)
        case .still: symbol
        }
    }
}

private struct CheckingIcon<Symbol: View>: View {
    let symbol: Symbol
    @State private var rotating = false

    var body: some View {
        symbol
            .rotationEffect(.degrees(rotating ? 360 : 0))
            .onAppear {
                withAnimation(.linear(duration: 1.6).repeatForever(autoreverses: false)) {
                    rotating = true
                }
            }
    }
}

private struct SuccessSeal: View {
    let size: CGFloat
    @State private var revealed = false

    var body: some View {
        Image(systemName: "seal.fill")
            .font(.system(size: size, weight: .medium))
            .foregroundStyle(.green.opacity(0.22))
            .overlay {
                Path { path in
                    path.move(to: CGPoint(x: size * 0.27, y: size * 0.51))
                    path.addLine(to: CGPoint(x: size * 0.45, y: size * 0.69))
                    path.addLine(to: CGPoint(x: size * 0.75, y: size * 0.30))
                }
                .trim(from: 0, to: revealed ? 1 : 0)
                .stroke(.green, style: StrokeStyle(lineWidth: size * 0.095, lineCap: .round, lineJoin: .round))
                .frame(width: size, height: size)
                .animation(.easeOut(duration: 0.30).delay(0.12), value: revealed)
            }
            .scaleEffect(revealed ? 1 : 0.76)
            .animation(.spring(response: 0.44, dampingFraction: 0.68), value: revealed)
            .onAppear { revealed = true }
    }
}

private struct OverviewRow: View {
    let app: App
    let showDate: Bool
    let action: () -> Void
    @State private var icon: NSImage?
    @State private var hovered = false

    var body: some View {
        let version = app.localizedVersionInformation?.compact(includeNew: app.updateAvailable) ?? "—"
        Button(action: action) {
            HStack(spacing: 10) {
                Group {
                    if let icon { Image(nsImage: icon).resizable() }
                    else { Color.clear }
                }.frame(width: 36, height: 36).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(app.name).fontWeight(.medium)
                    Text(version)
                        .truncationMode(app.updateAvailable ? .head : .middle)
                        .font(.caption).foregroundStyle(.secondary)
                }
                Spacer(minLength: 6)
                if showDate {
                    Text(app.updateDate, format: .dateTime.month().day())
                        .font(.callout).foregroundStyle(.secondary)
                        .fixedSize(horizontal: true, vertical: false)
                }
                Image(systemName: "chevron.forward").font(.caption.bold()).foregroundStyle(.tertiary)
            }
            .lineLimit(1)
            .padding(.horizontal, 12).padding(.vertical, 6)
            .contentShape(Rectangle())
            .background(hovered ? Color.primary.opacity(0.06) : .clear)
        }
        .buttonStyle(.plain)
        .help(app.name + "\n" + version)
        .onHover { hovered = $0 }
        .onAppear { IconCache.shared.icon(for: app) { icon = $0 } }
    }
}
