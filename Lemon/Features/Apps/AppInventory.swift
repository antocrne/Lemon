import AppKit

enum AppSource: String {
    case appStore = "App Store"
    case homebrew = "Homebrew"
    case apple = "Apple"
    case web = "Web"
}

struct InstalledApp: Identifiable, Hashable {
    let id: String
    let path: String
    let name: String
    let bundleID: String?
    let version: String?
    let executable: String?
    let source: AppSource
    let isProtected: Bool
    var size: Int64?
    var lastUsed: Date?

    static func == (a: InstalledApp, b: InstalledApp) -> Bool { a.id == b.id && a.size == b.size && a.lastUsed == b.lastUsed }
    func hash(into hasher: inout Hasher) { hasher.combine(id) }
}

struct Remnant: Identifiable, Hashable {
    let id: String
    let path: String
    let kind: String
    var size: Int64
    let needsAdmin: Bool
}

enum AppInventory {
    static let systemBundleIDs: Set<String> = ["com.apple.Safari", "com.apple.finder", "com.apple.AppStore",
                                               "com.apple.systempreferences", "com.apple.Terminal"]

    static func scan() -> [InstalledApp] {
        let roots = ["/Applications", "/Applications/Utilities", homePath + "/Applications"]
        let caskApps = homebrewCaskApps()
        var seen = Set<String>()
        var apps: [InstalledApp] = []

        func add(_ path: String) {
            let real = (path as NSString).resolvingSymlinksInPath
            guard !seen.contains(real), let bundle = Bundle(path: path) else { return }
            seen.insert(real)
            let info = bundle.infoDictionary ?? [:]
            let id = bundle.bundleIdentifier
            let name = FileManager.default.displayName(atPath: path).replacingOccurrences(of: ".app", with: "")
            let source: AppSource
            if DiskUsage.exists(path + "/Contents/_MASReceipt/receipt") { source = .appStore }
            else if caskApps.contains((path as NSString).lastPathComponent) { source = .homebrew }
            else if id?.hasPrefix("com.apple.") == true { source = .apple }
            else { source = .web }
            let protected = (id.map { systemBundleIDs.contains($0) } ?? false) || real.hasPrefix("/System")
            let lastUsed = NSMetadataItem(url: URL(fileURLWithPath: path))?.value(forAttribute: "kMDItemLastUsedDate") as? Date
            apps.append(InstalledApp(id: real, path: path, name: name, bundleID: id,
                                     version: info["CFBundleShortVersionString"] as? String,
                                     executable: info["CFBundleExecutable"] as? String,
                                     source: source, isProtected: protected, size: nil, lastUsed: lastUsed))
        }

        for root in roots {
            for child in DiskUsage.children(of: root, includeHidden: false) {
                if child.hasSuffix(".app") {
                    add(child)
                } else if child != "/Applications/Utilities" {
                    // Dossiers d'éditeur (ex. « Adobe Photoshop 2025/ »)
                    for nested in DiskUsage.children(of: child, includeHidden: false) where nested.hasSuffix(".app") {
                        add(nested)
                    }
                }
            }
        }
        return apps.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    private static func homebrewCaskApps() -> Set<String> {
        var names = Set<String>()
        for room in ["/opt/homebrew/Caskroom", "/usr/local/Caskroom"] {
            for cask in DiskUsage.children(of: room) {
                for version in DiskUsage.children(of: cask) {
                    for item in DiskUsage.children(of: version) where item.hasSuffix(".app") {
                        names.insert((item as NSString).lastPathComponent)
                    }
                }
            }
        }
        return names
    }

    // MARK: Restes d'une app

    private static let genericNames: Set<String> = ["electron", "app", "main", "launcher", "helper", "updater", "java",
                                                     "python", "node", "run", "start", "setup", "install", "uninstall",
                                                     "google", "microsoft", "adobe", "apple", "code"]

    static func remnants(for app: InstalledApp) -> [Remnant] {
        guard let bundleID = app.bundleID?.lowercased() else { return [] }
        let names = Set([app.name, app.executable ?? ""].map { $0.lowercased() })
            .filter { $0.count >= 4 && !genericNames.contains($0) }
        let h = homePath
        let locations: [(String, String, Bool)] = [
            ("\(h)/Library/Application Support", "Support d'application", false),
            ("\(h)/Library/Caches", "Caches", false),
            ("\(h)/Library/Preferences", "Préférences", false),
            ("\(h)/Library/Preferences/ByHost", "Préférences", false),
            ("\(h)/Library/Containers", "Conteneur", false),
            ("\(h)/Library/Group Containers", "Conteneur partagé", false),
            ("\(h)/Library/Saved Application State", "État des fenêtres", false),
            ("\(h)/Library/HTTPStorages", "Données web", false),
            ("\(h)/Library/WebKit", "Données web", false),
            ("\(h)/Library/Cookies", "Cookies", false),
            ("\(h)/Library/Logs", "Journaux", false),
            ("\(h)/Library/LaunchAgents", "Agent de démarrage", false),
            ("\(h)/Library/Application Scripts", "Scripts", false),
            ("/Library/Application Support", "Support (tous les utilisateurs)", true),
            ("/Library/Caches", "Caches (système)", true),
            ("/Library/Preferences", "Préférences (système)", true),
            ("/Library/LaunchAgents", "Agent (tous les utilisateurs)", true),
            ("/Library/LaunchDaemons", "Service système", true),
            ("/Library/PrivilegedHelperTools", "Outil privilégié", true),
            ("/Library/Logs", "Journaux (système)", true),
        ]
        var found: [Remnant] = []
        var seen = Set<String>()
        for (dir, kind, admin) in locations {
            for path in DiskUsage.children(of: dir) {
                let entry = (path as NSString).lastPathComponent.lowercased()
                guard !seen.contains(path), matches(entry, bundleID: bundleID, names: names) || launchItem(path, pointsInto: app.path) else {
                    continue
                }
                seen.insert(path)
                found.append(Remnant(id: path, path: path, kind: kind, size: DiskUsage.allocatedSize(path), needsAdmin: admin))
            }
        }
        return found.sorted { $0.size > $1.size }
    }

    static func matches(_ entry: String, bundleID: String, names: Set<String>) -> Bool {
        var stem = entry
        for ext in [".plist", ".savedstate", ".binarycookies", ".log"] where stem.hasSuffix(ext) {
            stem = String(stem.dropLast(ext.count))
        }
        if stem == bundleID || stem.hasPrefix(bundleID + ".") { return true }
        if stem.hasSuffix("." + bundleID) { return true }
        return names.contains(stem)
    }

    private static func launchItem(_ path: String, pointsInto appPath: String) -> Bool {
        guard path.hasSuffix(".plist"), path.contains("/Launch"),
              let plist = NSDictionary(contentsOfFile: path) as? [String: Any] else { return false }
        let program = (plist["Program"] as? String) ?? (plist["ProgramArguments"] as? [String])?.first
        return program?.hasPrefix(appPath + "/") ?? false
    }

    // MARK: Désinstallation

    struct UninstallReport {
        var removedApps: [String] = []
        var freed: Int64 = 0
        var failures: [(String, String)] = []
    }

    static func uninstall(_ app: InstalledApp, remnants: [Remnant]) async -> UninstallReport {
        var report = UninstallReport()
        if let id = app.bundleID {
            let running = NSRunningApplication.runningApplications(withBundleIdentifier: id)
            running.forEach { $0.terminate() }
            for _ in 0..<20 where running.contains(where: { !$0.isTerminated }) {
                try? await Task.sleep(for: .milliseconds(250))
            }
            if running.contains(where: { !$0.isTerminated }) {
                report.failures.append((app.name, "L'application refuse de se fermer."))
                return report
            }
        }

        var adminPaths: [String] = []
        let appSize = app.size ?? 0
        if let failure = FileRemover.remove(app.path, mode: .trash) {
            if failure == .permission { adminPaths.append(app.path) } else { report.failures.append((app.path, failure.rawValue)) }
        } else {
            report.freed += appSize
        }

        let uid = getuid()
        for r in remnants {
            if r.needsAdmin { adminPaths.append(r.path); continue }
            if r.path.contains("/LaunchAgents/") {
                _ = await Shell.run("/bin/launchctl", ["bootout", "gui/\(uid)", r.path])
            }
            if let failure = FileRemover.remove(r.path, mode: .trash) {
                if failure == .permission { adminPaths.append(r.path) } else if failure != .missing { report.failures.append((r.path, failure.rawValue)) }
            } else {
                report.freed += r.size
            }
        }

        if !adminPaths.isEmpty {
            let script = adminPaths.filter(Safety.isRemovable).map { p -> String in
                let q = Shell.quote(p)
                if p.contains("/LaunchDaemons/") { return "launchctl bootout system \(q) 2>/dev/null; rm -rf \(q)" }
                return "rm -rf \(q)"
            }.joined(separator: "; ")
            let result = await Shell.admin(script)
            if result.ok {
                report.freed += remnants.filter { adminPaths.contains($0.path) }.reduce(0) { $0 + $1.size }
                if adminPaths.contains(app.path) { report.freed += appSize }
            } else {
                let reason = Shell.userCancelled(result) ? "Accès administrateur refusé" : "Suppression impossible"
                adminPaths.forEach { report.failures.append(($0, reason)) }
            }
        }
        if !DiskUsage.exists(app.path) { report.removedApps.append(app.name) }
        return report
    }
}
