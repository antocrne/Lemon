import Foundation
import AppKit
import Darwin

let homePath = NSHomeDirectory()

enum DiskUsage {
    /// Taille réellement occupée sur le disque, sans suivre les liens ni changer de volume.
    static func allocatedSize(_ path: String, isCancelled: () -> Bool = { false }) -> Int64 {
        var st = stat()
        guard lstat(path, &st) == 0 else { return 0 }
        if (st.st_mode & S_IFMT) != S_IFDIR { return Int64(st.st_blocks) * 512 }

        guard let cPath = strdup(path) else { return 0 }
        defer { free(cPath) }
        var argv: [UnsafeMutablePointer<CChar>?] = [cPath, nil]
        guard let fts = fts_open(&argv, FTS_PHYSICAL | FTS_NOCHDIR | FTS_XDEV, nil) else { return 0 }
        defer { fts_close(fts) }

        var total: Int64 = 0
        var visited = 0
        while let entry = fts_read(fts) {
            switch Int32(entry.pointee.fts_info) {
            case FTS_F, FTS_SL, FTS_SLNONE, FTS_DEFAULT, FTS_DP:
                if let sp = entry.pointee.fts_statp { total += Int64(sp.pointee.st_blocks) * 512 }
            default:
                break
            }
            visited += 1
            if visited & 0x3FF == 0, isCancelled() { break }
        }
        return total
    }

    static func exists(_ path: String) -> Bool {
        var st = stat()
        return lstat(path, &st) == 0
    }

    static func modificationDate(_ path: String) -> Date? {
        var st = stat()
        guard lstat(path, &st) == 0 else { return nil }
        return Date(timeIntervalSince1970: TimeInterval(st.st_mtimespec.tv_sec))
    }

    static func children(of path: String, includeHidden: Bool = true) -> [String] {
        guard let names = try? FileManager.default.contentsOfDirectory(atPath: path) else { return [] }
        return names
            .filter { includeHidden || !$0.hasPrefix(".") }
            .filter { $0 != ".DS_Store" && $0 != ".localized" }
            .map { (path as NSString).appendingPathComponent($0) }
    }
}

enum Glob {
    /// Développe `~`, `*` et `{a,b}`. Ne renvoie que les chemins existants.
    static func expand(_ pattern: String) -> [String] {
        var gt = glob_t()
        defer { globfree(&gt) }
        guard Darwin.glob(pattern, GLOB_TILDE | GLOB_BRACE, nil, &gt) == 0 else { return [] }
        var result: [String] = []
        for i in 0..<Int(gt.gl_pathc) {
            if let p = gt.gl_pathv[i] { result.append(String(cString: p)) }
        }
        return result
    }
}

enum RemovalMode: String, CaseIterable, Identifiable {
    case trash, permanent
    var id: String { rawValue }
    var title: String { self == .trash ? "Corbeille" : "Définitif" }
    var detail: String {
        self == .trash ? "Les éléments restent récupérables dans la Corbeille." : "L'espace est libéré immédiatement."
    }
}

enum RemovalFailure: String {
    case permission = "Permission refusée"
    case missing = "Absent ou déjà supprimé"
    case protected = "Élément protégé"
    case other = "Erreur inattendue"
}

enum Safety {
    /// Dossiers que Lemon refuse toujours de supprimer, même à la demande.
    static let forbidden: Set<String> = {
        let h = homePath
        var set: Set<String> = ["/", "/System", "/Library", "/Applications", "/Users", "/usr", "/bin", "/sbin",
                                "/private", "/private/var", "/private/etc", "/opt", "/opt/homebrew", "/Volumes", "/cores"]
        let homeChildren = ["", "Library", "Desktop", "Documents", "Downloads", "Pictures", "Movies", "Music", "Public",
                            "Applications", ".Trash", "Library/Caches", "Library/Application Support", "Library/Preferences",
                            "Library/Containers", "Library/Group Containers", "Library/Logs", "Library/Mobile Documents",
                            "Library/Keychains", "Library/Mail", "Library/Messages", "Library/CloudStorage"]
        for c in homeChildren { set.insert(c.isEmpty ? h : h + "/" + c) }
        return set
    }()

    static let forbiddenPrefixes = ["/System/", "/usr/bin", "/usr/lib", "/usr/sbin", "/bin/", "/sbin/",
                                    homePath + "/Library/Keychains"]

    static func isRemovable(_ path: String) -> Bool {
        let p = (path as NSString).standardizingPath
        if forbidden.contains(p) { return false }
        if forbiddenPrefixes.contains(where: { p.hasPrefix($0) }) { return false }
        return true
    }

    static func isUserProtected(_ path: String, protected: [String]) -> Bool {
        protected.contains { path == $0 || path.hasPrefix($0 + "/") }
    }
}

enum FileRemover {
    @discardableResult
    static func remove(_ path: String, mode: RemovalMode) -> RemovalFailure? {
        guard Safety.isRemovable(path) else { return .protected }
        guard DiskUsage.exists(path) else { return .missing }
        let url = URL(fileURLWithPath: path)
        do {
            switch mode {
            case .trash: try FileManager.default.trashItem(at: url, resultingItemURL: nil)
            case .permanent: try FileManager.default.removeItem(at: url)
            }
            return nil
        } catch let error as NSError {
            return classify(error)
        }
    }

    static func classify(_ error: NSError) -> RemovalFailure {
        if error.domain == NSCocoaErrorDomain {
            switch error.code {
            case NSFileNoSuchFileError, NSFileReadNoSuchFileError: return .missing
            case NSFileWriteNoPermissionError, NSFileReadNoPermissionError: return .permission
            default: break
            }
        }
        if let underlying = error.userInfo[NSUnderlyingErrorKey] as? NSError, underlying.domain == NSPOSIXErrorDomain {
            if underlying.code == Int(EPERM) || underlying.code == Int(EACCES) { return .permission }
            if underlying.code == Int(ENOENT) { return .missing }
        }
        return .other
    }

    static func reveal(_ path: String) {
        NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: path)])
    }

    static func copyPath(_ path: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(path, forType: .string)
    }
}

enum Permissions {
    /// Vrai si Lemon peut lire les zones protégées par TCC.
    static var hasFullDiskAccess: Bool {
        let probes = ["/Library/Application Support/com.apple.TCC/TCC.db",
                      homePath + "/Library/Safari/Bookmarks.plist",
                      homePath + "/Library/Safari/CloudTabs.db"]
        for probe in probes where DiskUsage.exists(probe) {
            let fd = open(probe, O_RDONLY)
            if fd >= 0 { close(fd); return true }
            return false
        }
        return (try? FileManager.default.contentsOfDirectory(atPath: homePath + "/Library/Safari")) != nil
    }

    static func openFullDiskAccessSettings() {
        openSettings(["x-apple.systempreferences:com.apple.settings.PrivacySecurity.extension?Privacy_AllFiles",
                      "x-apple.systempreferences:com.apple.preference.security?Privacy_AllFiles"])
    }

    static func openLoginItemsSettings() {
        openSettings(["x-apple.systempreferences:com.apple.LoginItems-Settings.extension"])
    }

    /// Essaie chaque URL de Réglages Système (identifiant récent d'abord), puis ouvre l'app en dernier recours.
    /// Réglages est ensuite forcé au premier plan : sinon sa fenêtre peut rester derrière Lemon.
    private static func openSettings(_ candidates: [String]) {
        NSApp.yieldActivation(toApplicationWithBundleIdentifier: "com.apple.systempreferences")
        let opened = candidates.contains { string in
            guard let url = URL(string: string) else { return false }
            return NSWorkspace.shared.open(url)
        }
        if !opened {
            NSWorkspace.shared.open(URL(fileURLWithPath: "/System/Applications/System Settings.app"))
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
            NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.systempreferences")
                .first?.activate(options: [.activateAllWindows])
        }
    }
}

enum RunningApps {
    /// Bundle IDs (en minuscules) → nom de l'app ouverte.
    static func snapshot() -> [String: String] {
        var map: [String: String] = [:]
        for app in NSWorkspace.shared.runningApplications {
            guard let id = app.bundleIdentifier?.lowercased() else { continue }
            map[id] = app.localizedName ?? id
        }
        return map
    }

    static func appName(forBundleID id: String) -> String? {
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: id) else { return nil }
        return FileManager.default.displayName(atPath: url.path).replacingOccurrences(of: ".app", with: "")
    }
}

extension String {
    /// Remplace le dossier personnel par `~` pour l'affichage.
    var abbreviatingHome: String {
        hasPrefix(homePath) ? "~" + dropFirst(homePath.count) : self
    }

    var looksLikeBundleID: Bool {
        let parts = split(separator: ".")
        guard parts.count >= 3, parts.allSatisfy({ !$0.isEmpty }) else { return false }
        return allSatisfy { $0.isLetter || $0.isNumber || $0 == "." || $0 == "-" || $0 == "_" }
    }
}
