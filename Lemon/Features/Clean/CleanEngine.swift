import Foundation

struct CleanItem: Identifiable, Hashable {
    let id: String
    let name: String
    let category: CleanCategory
    let paths: [String]
    let contentsOnly: Bool
    let safety: CleanSafety
    let apps: [String]
    var size: Int64 = 0
    /// Nom de l'app ouverte qui empêche le nettoyage.
    var blockedBy: String?

    var detail: String {
        paths.count == 1 ? paths[0].abbreviatingHome : "\(paths.count) emplacements · \(paths[0].abbreviatingHome)"
    }

    var recommended: Bool { safety == .safe && blockedBy == nil }

    static func == (a: CleanItem, b: CleanItem) -> Bool { a.id == b.id && a.size == b.size && a.blockedBy == b.blockedBy }
    func hash(into hasher: inout Hasher) { hasher.combine(id) }
}

enum SkipReason: String, CaseIterable {
    case running = "Ignoré : application ouverte"
    case permission = "Ignoré : permission"
    case missing = "Ignoré : absent ou vide"
    case protected = "Ignoré : élément protégé"
    case failed = "Échec"
}

struct CleanResult {
    var mode: RemovalMode
    var freed: Int64 = 0
    var cleanedItems = 0
    var issues: [(path: String, reason: SkipReason)] = []
    var cancelled = false

    func issues(for reason: SkipReason) -> [String] { issues.filter { $0.reason == reason }.map(\.path) }
}

enum CleanEngine {
    // MARK: Analyse

    static func candidates(protected: [String], running: [String: String]) -> [CleanItem] {
        var items: [CleanItem] = []
        var claimed = Set<String>()

        func blocker(_ apps: [String]) -> String? {
            apps.lazy.compactMap { running[$0.lowercased()] }.first
        }

        for rule in CleanCatalog.rules {
            var paths: [String] = []
            for pattern in rule.paths {
                for p in Glob.expand(pattern) {
                    let standardized = (p as NSString).standardizingPath
                    guard !Safety.isUserProtected(standardized, protected: protected) else { continue }
                    paths.append(standardized)
                    claimed.insert(standardized)
                }
            }
            guard !paths.isEmpty else { continue }
            if rule.splitMatches {
                for p in paths {
                    items.append(CleanItem(id: p, name: (p as NSString).lastPathComponent, category: rule.category,
                                           paths: [p], contentsOnly: false, safety: rule.safety, apps: rule.apps))
                }
            } else {
                items.append(CleanItem(id: rule.id, name: rule.name, category: rule.category, paths: paths,
                                       contentsOnly: rule.contentsOnly, safety: rule.safety, apps: rule.apps,
                                       blockedBy: blocker(rule.apps)))
            }
        }

        func isClaimed(_ path: String) -> Bool {
            claimed.contains { $0 == path || $0.hasPrefix(path + "/") || path.hasPrefix($0 + "/") }
        }

        // Caches génériques de ~/Library/Caches, un élément par dossier.
        for path in DiskUsage.children(of: homePath + "/Library/Caches") {
            let name = (path as NSString).lastPathComponent
            guard !CleanCatalog.blockedCacheNames.contains(name), !isClaimed(path),
                  !Safety.isUserProtected(path, protected: protected) else { continue }
            let isApple = name.hasPrefix("com.apple.")
            let apps = name.looksLikeBundleID ? [name] : []
            items.append(CleanItem(id: "cache:" + path, name: displayName(forFolder: name), category: isApple ? .system : .apps,
                                   paths: [path], contentsOnly: true, safety: .safe, apps: apps, blockedBy: blocker(apps)))
        }

        // Journaux d'applications.
        for path in DiskUsage.children(of: homePath + "/Library/Logs") {
            let name = (path as NSString).lastPathComponent
            guard !isClaimed(path), !Safety.isUserProtected(path, protected: protected) else { continue }
            items.append(CleanItem(id: "log:" + path, name: displayName(forFolder: name), category: .logs,
                                   paths: [path], contentsOnly: false, safety: .safe, apps: []))
        }
        return items
    }

    static func displayName(forFolder name: String) -> String {
        if name.looksLikeBundleID {
            if let app = RunningApps.appName(forBundleID: name) { return app }
            let parts = name.split(separator: ".").map(String.init)
            let last = parts.last.map { $0.prefix(1).uppercased() + $0.dropFirst() } ?? name
            // « me.proton.pass.electron.ShipIt » → « Proton Pass · ShipIt »
            if parts.count > 3 {
                for length in stride(from: parts.count - 1, through: 3, by: -1) {
                    if let app = RunningApps.appName(forBundleID: parts.prefix(length).joined(separator: ".")) {
                        return "\(app) · \(last)"
                    }
                }
            }
            return last
        }
        return name
    }

    static func measure(_ item: CleanItem) -> CleanItem {
        var copy = item
        copy.size = item.paths.reduce(0) { $0 + DiskUsage.allocatedSize($1, isCancelled: { Task.isCancelled }) }
        return copy
    }

    static func scan(protected: [String], running: [String: String],
                     progress: @escaping @Sendable (String, Double) -> Void,
                     found: @escaping @Sendable (CleanItem) -> Void) async {
        let list = candidates(protected: protected, running: running)
        guard !list.isEmpty else { return }
        await withTaskGroup(of: CleanItem.self) { group in
            var next = 0
            let width = 6
            while next < min(width, list.count) {
                let item = list[next]
                group.addTask { measure(item) }
                next += 1
            }
            var done = 0
            while let measured = await group.next() {
                done += 1
                progress(measured.name, Double(done) / Double(list.count))
                if measured.size > 0 { found(measured) }
                if Task.isCancelled { group.cancelAll(); break }
                if next < list.count {
                    let item = list[next]
                    group.addTask { measure(item) }
                    next += 1
                }
            }
        }
    }

    // MARK: Nettoyage

    static func clean(_ items: [CleanItem], mode: RemovalMode, protected: [String], running: [String: String],
                      progress: @escaping @Sendable (String, Double) -> Void) -> CleanResult {
        var result = CleanResult(mode: mode)
        for (index, item) in items.enumerated() {
            if Task.isCancelled { result.cancelled = true; break }
            progress(item.name, Double(index) / Double(max(items.count, 1)))

            if item.apps.contains(where: { running[$0.lowercased()] != nil }) {
                result.issues.append((item.detail, .running))
                continue
            }
            let itemMode: RemovalMode = item.category == .trash ? .permanent : mode
            var failures = 0
            for root in item.paths {
                let targets = item.contentsOnly ? DiskUsage.children(of: root) : [root]
                for target in targets {
                    if Safety.isUserProtected(target, protected: protected) {
                        result.issues.append((target, .protected)); continue
                    }
                    guard let failure = FileRemover.remove(target, mode: itemMode) else { continue }
                    switch failure {
                    case .missing: break
                    case .permission: failures += 1; result.issues.append((target, .permission))
                    case .protected: failures += 1; result.issues.append((target, .protected))
                    case .other: failures += 1; result.issues.append((target, .failed))
                    }
                }
            }
            if failures == 0 {
                result.freed += item.size
            } else {
                let remaining = item.paths.reduce(Int64(0)) { $0 + DiskUsage.allocatedSize($1) }
                result.freed += max(0, item.size - remaining)
            }
            result.cleanedItems += 1
        }
        return result
    }
}
