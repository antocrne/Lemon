import AppKit

struct StartupItem: Identifiable, Hashable {
    enum Scope: String {
        case user = "Votre session"
        case allUsers = "Tous les utilisateurs"
        case system = "Service système"
    }

    let id: String
    let path: String
    let label: String
    let displayName: String
    let program: String?
    let programMissing: Bool
    let scope: Scope
    let runAtLoad: Bool
    let keepAlive: Bool
    let isLoaded: Bool?
}

enum StartupScanner {
    static func scan() -> [StartupItem] {
        let loaded = loadedUserLabels()
        let dirs: [(String, StartupItem.Scope)] = [
            (homePath + "/Library/LaunchAgents", .user),
            ("/Library/LaunchAgents", .allUsers),
            ("/Library/LaunchDaemons", .system),
        ]
        var items: [StartupItem] = []
        for (dir, scope) in dirs {
            for path in DiskUsage.children(of: dir) where path.hasSuffix(".plist") {
                guard let plist = NSDictionary(contentsOfFile: path) as? [String: Any] else { continue }
                let label = plist["Label"] as? String ?? ((path as NSString).lastPathComponent as NSString).deletingPathExtension
                let program = (plist["Program"] as? String) ?? (plist["ProgramArguments"] as? [String])?.first
                let usesBundleProgram = plist["BundleProgram"] != nil
                let missing = !usesBundleProgram && (program.map { $0.hasPrefix("/") && !DiskUsage.exists($0) } ?? false)
                let keepAlive = (plist["KeepAlive"] as? Bool) ?? (plist["KeepAlive"] is [String: Any])
                items.append(StartupItem(
                    id: path, path: path, label: label, displayName: displayName(label: label, plist: plist, program: program),
                    program: program, programMissing: missing, scope: scope,
                    runAtLoad: plist["RunAtLoad"] as? Bool ?? false, keepAlive: keepAlive,
                    isLoaded: scope == .system ? nil : loaded.contains(label)))
            }
        }
        return items.sorted { ($0.programMissing ? 0 : 1, $0.displayName.lowercased()) < ($1.programMissing ? 0 : 1, $1.displayName.lowercased()) }
    }

    private static func displayName(label: String, plist: [String: Any], program: String?) -> String {
        if let ids = plist["AssociatedBundleIdentifiers"] as? [String], let id = ids.first, let name = RunningApps.appName(forBundleID: id) {
            return name
        }
        if let program, let range = program.range(of: ".app/") {
            return ((String(program[..<range.lowerBound]) as NSString).lastPathComponent)
        }
        return label
    }

    private static func loadedUserLabels() -> Set<String> {
        let out = Shell.runSync("/bin/launchctl", ["list"], timeout: 5).out
        return Set(out.split(separator: "\n").dropFirst().compactMap { line in
            let cols = line.split(separator: "\t")
            return cols.count == 3 ? String(cols[2]) : nil
        })
    }

    static func remove(_ item: StartupItem) async -> String? {
        switch item.scope {
        case .user:
            _ = await Shell.run("/bin/launchctl", ["bootout", "gui/\(getuid())", item.path])
            return FileRemover.remove(item.path, mode: .trash)?.rawValue
        case .allUsers, .system:
            let q = Shell.quote(item.path)
            let domain = item.scope == .system ? "system" : "gui/\(getuid())"
            let r = await Shell.admin("launchctl bootout \(domain) \(q) 2>/dev/null; rm -f \(q)")
            return r.ok ? nil : (Shell.userCancelled(r) ? "Accès administrateur refusé" : r.err)
        }
    }
}

enum OrphanScanner {
    /// Restes d'applications qui ne sont plus installées.
    static func scan(installedIDs: Set<String>) -> [Remnant] {
        let h = homePath
        let dirs: [(String, String)] = [
            ("\(h)/Library/Application Support", "Support d'application"),
            ("\(h)/Library/Caches", "Caches"),
            ("\(h)/Library/Preferences", "Préférences"),
            ("\(h)/Library/Containers", "Conteneur"),
            ("\(h)/Library/Saved Application State", "État des fenêtres"),
            ("\(h)/Library/HTTPStorages", "Données web"),
            ("\(h)/Library/WebKit", "Données web"),
        ]
        let installed = installedIDs.map { $0.lowercased() }
        // Un éditeur dont une app est encore installée garde souvent des aides partagées :
        // on ne les signale pas comme orphelines.
        let vendors = Set(installed.compactMap(vendor(of:)))
        let running = Set(RunningApps.snapshot().keys)
        var results: [Remnant] = []
        for (dir, kind) in dirs {
            for path in DiskUsage.children(of: dir) {
                var stem = (path as NSString).lastPathComponent
                for ext in [".plist", ".savedState", ".binarycookies"] where stem.hasSuffix(ext) {
                    stem = String(stem.dropLast(ext.count))
                }
                let id = stem.lowercased()
                guard stem.looksLikeBundleID,
                      !id.hasPrefix("com.apple."), !id.hasPrefix("group."), !id.hasPrefix("systemgroup."),
                      !id.hasPrefix("com.antoine.lemon"), !running.contains(id),
                      !toolPrefixes.contains(where: { id.hasPrefix($0) }),
                      !(vendor(of: id).map(vendors.contains) ?? false),
                      !installed.contains(where: { id == $0 || id.hasPrefix($0 + ".") || $0.hasPrefix(id + ".") }),
                      NSWorkspace.shared.urlForApplication(withBundleIdentifier: stem) == nil else { continue }
                let size = DiskUsage.allocatedSize(path)
                guard size > 0 else { continue }
                results.append(Remnant(id: path, path: path, kind: kind, size: size, needsAdmin: false))
            }
        }
        return results.sorted { $0.size > $1.size }
    }

    /// Caches d'outils en ligne de commande, sans app associée.
    private static let toolPrefixes = ["org.swift.", "org.python.", "org.llvm.", "org.nodejs.", "org.rust-lang.",
                                       "com.github.", "io.github.", "org.homebrew.", "sh.brew."]

    /// « com.adobe.photoshop » → « com.adobe ».
    private static func vendor(of id: String) -> String? {
        let parts = id.split(separator: ".")
        guard parts.count >= 3 else { return nil }
        return parts.prefix(2).joined(separator: ".")
    }
}
