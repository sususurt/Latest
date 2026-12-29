//
//  AppListSnapshot.swift
//  Latest
//
//  Created by Max Langer on 08.01.22.
//  Copyright © 2022 Max Langer. All rights reserved.
//

/// Describes the contents of the app list.
///
/// This structure supports the following states:
/// - All apps with updates available
/// - All installed apps, separated from the ones with updates through sections
/// - A filtered list of apps based on a given filter string
struct AppListSnapshot {
	
	/// The query after which apps can be filtered
	let filterQuery: String?
	
	/// The apps from which the content is created
	let apps: [App]
	
	/// Initializes the snapshot with the given list of apps and filter query.
    struct Options {
        let installed = AppListSettings.shared.showInstalledUpdates
        let ignored = AppListSettings.shared.showIgnoredUpdates
        let unsupported = AppListSettings.shared.includeUnsupportedApps
        let limited = AppListSettings.shared.includeAppsWithLimitedSupport
        let order = AppListSettings.shared.sortOrder
    }

    enum Group: CaseIterable {
        case updating, attention, ready, external, installed, ignored

        init(_ app: App) {
            if app.isUpdating { self = .updating }
            else if app.isIgnored { self = .ignored }
            else if app.error != nil && app.supported { self = .attention }
            else if app.updateAvailable { self = app.usesBuiltInUpdater ? .ready : .external }
            else { self = .installed }
        }

        var label: String {
            switch self {
            case .updating: return enhancedText("Updating", "正在更新")
            case .attention: return enhancedText("Check failed", "检查失败")
            case .ready: return enhancedText("Ready to update", "可直接更新")
            case .external: return enhancedText("Update externally", "前往外部更新")
            case .installed: return enhancedText("Installed", "已安装")
            case .ignored: return enhancedText("Ignored", "已忽略")
            }
        }
    }

    let entries: [Entry]

    init(withApps apps: [App], filterQuery: String?, options: Options = Options()) {
        self.apps = apps
        self.filterQuery = filterQuery
        var sections = [Group: [App]]()
        for app in apps {
            if let query = filterQuery, !app.name.localizedCaseInsensitiveContains(query) { continue }
            let group = Group(app)
            if !options.installed && (group == .installed || group == .attention) { continue }
            if !options.ignored && group == .ignored { continue }
            if !options.unsupported && !app.supported { continue }
            if !options.limited && group == .external && app.source == .homebrew { continue }
            sections[group, default: []].append(app)
        }
        var rows = [Entry]()
        for group in Group.allCases {
            guard var members = sections[group] else { continue }
            members.sort {
                if options.order == .updateDate && $0.updateDate != $1.updateDate { return $0.updateDate > $1.updateDate }
                let order = $0.name.localizedStandardCompare($1.name)
                return order == .orderedSame ? $0.fileURL.path < $1.fileURL.path : order == .orderedAscending
            }
            let title = group.label
            rows.append(.section(Section(title: title, shortTitle: title, numberOfApps: members.count)))
            rows.append(contentsOf: members.map(Entry.app))
        }
        entries = rows
    }

	func app(at index: Int) -> App? {
		if entries.indices.contains(index), case .app(let app) = self.entries[index] {
			return app
		}
		
		return nil
	}
	
	func index(of app: App) -> Int? {
		return self.entries.firstIndex(where: { $0.isSimilar(to: .app(app)) })
	}
	
	func contains(_ app: App) -> Bool {
		return self.apps.contains { $0.identifier == app.identifier }
	}
	
	/// Returns whether there is a section at the given index
	func isSectionHeader(at index: Int) -> Bool {
		if entries.indices.contains(index), case .section(_) = self.entries[index] {
			return true
		}
		
		return false
	}
	
	
	// MARK: - Section Builder
	
}

extension AppListSnapshot {
	
	/// Defines one entry in the filtered update.
	enum Entry: Equatable, Hashable {
		
		/// Represents one app in the list.
		case app(App)
		
		/// Represents one section header in the list.
		case section(Section)
		
		func isSimilar(to entry: Entry) -> Bool {
			switch self {
			case .app(let app):
				if case .app(let other) = entry {
					return app.identifier == other.identifier
				}
			case .section(let section):
				if case .section(let other) = entry {
					return section.title == other.title
				}
			}
			
			return false
		}
		
	}
	
	/// A section used for grouping multiple results.
	struct Section: Equatable, Hashable {
		
		/// The title of the section.
		let title: String
		
		/// A shorter representation of the sections title.
		let shortTitle: String
		
		/// The number of apps this section encloses.
		let numberOfApps: Int
		
		
		// MARK: - Protocol Overrides
		
		/// Exclude the number of apps from the function
		static func ==(lhs: Section, rhs: Section) -> Bool {
			return lhs.title == rhs.title && lhs.numberOfApps == rhs.numberOfApps
		}
		
		/// Exclude the number of apps from the function
		func hash(into hasher: inout Hasher) {
			hasher.combine(title)
		}
		
	}
}
