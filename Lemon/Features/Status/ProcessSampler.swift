import Foundation
import AppKit

struct ProcessRow: Identifiable, Hashable {
    let pid: Int32
    let ppid: Int32
    let cpu: Double
    let memory: Int64
    let state: String
    let user: String
    let command: String

    var id: Int32 { pid }
    var name: String {
        let last = (command as NSString).lastPathComponent
        return last.isEmpty ? command : last
    }
    /// Processus de macOS : on ne propose pas de les arrêter.
    var isSystem: Bool {
        user == "root" || user.hasPrefix("_") || pid < 100
            || command.hasPrefix("/System/") || command.hasPrefix("/usr/") || command.hasPrefix("/sbin/")
            || command.hasPrefix("/Library/Apple/")
    }
}

enum ProcessSampler {
    static func sample() -> [ProcessRow] {
        let r = Shell.runSync("/bin/ps", ["-axo", "pid=,ppid=,pcpu=,rss=,state=,user=,comm="], timeout: 10)
        guard r.ok else { return [] }
        var rows: [ProcessRow] = []
        for line in r.out.split(separator: "\n") {
            let parts = line.split(separator: " ", maxSplits: 6, omittingEmptySubsequences: true)
            guard parts.count == 7, let pid = Int32(parts[0]), let ppid = Int32(parts[1]) else { continue }
            let cpu = Double(parts[2].replacingOccurrences(of: ",", with: ".")) ?? 0
            let rss = (Int64(parts[3]) ?? 0) * 1024
            rows.append(ProcessRow(pid: pid, ppid: ppid, cpu: cpu, memory: rss, state: String(parts[4]),
                                   user: String(parts[5]), command: String(parts[6])))
        }
        return rows
    }

    /// Nom et icône d'app par PID, mis en cache : la liste est redessinée toutes les deux secondes.
    private final class Identity {
        let name: String
        let icon: NSImage?
        init(name: String, icon: NSImage?) { self.name = name; self.icon = icon }
    }
    private static let identities = NSCache<NSString, Identity>()

    private static func identity(_ row: ProcessRow) -> Identity {
        let key = "\(row.pid):\(row.command)" as NSString
        if let cached = identities.object(forKey: key) { return cached }
        let app = NSRunningApplication(processIdentifier: row.pid)
        let identity = Identity(name: app?.localizedName ?? row.name, icon: app?.icon)
        identities.setObject(identity, forKey: key)
        return identity
    }

    static func displayName(_ row: ProcessRow) -> String { identity(row).name }

    static func icon(_ row: ProcessRow) -> NSImage? { identity(row).icon }

    enum StopError: LocalizedError {
        case protected, permission, missing, other(Int32)
        var errorDescription: String? {
            switch self {
            case .protected: "Processus système, impossible de l'arrêter."
            case .permission: "Permission refusée."
            case .missing: "Le processus n'existe plus."
            case .other(let code): "Échec (\(code))."
            }
        }
    }

    static func stop(_ row: ProcessRow, force: Bool) -> StopError? {
        if row.pid <= 1 || row.pid == getpid() { return .protected }
        if !force, let app = NSRunningApplication(processIdentifier: row.pid) {
            return app.terminate() ? nil : .other(0)
        }
        if kill(row.pid, force ? SIGKILL : SIGTERM) == 0 { return nil }
        switch errno {
        case EPERM: return .permission
        case ESRCH: return .missing
        default: return .other(errno)
        }
    }
}

/// Réponse à « Pourquoi ce processus tourne-t-il ? ».
struct ProcessExplanation {
    var summary = ""
    var chain: [String] = []
    var executable = ""
    var started: String?
    var launchdLabel: String?
    var ports: [String] = []
    var workingDirectory: String?
    var openFiles: Int?
    var warnings: [String] = []

    static func build(for row: ProcessRow, all: [ProcessRow]) async -> ProcessExplanation {
        await Task.detached(priority: .userInitiated) { compute(row, all) }.value
    }

    private static func compute(_ row: ProcessRow, _ all: [ProcessRow]) -> ProcessExplanation {
        var e = ProcessExplanation()
        let byPID = Dictionary(all.map { ($0.pid, $0) }, uniquingKeysWith: { a, _ in a })
        var cursor: ProcessRow? = row
        var guardCount = 0
        while let p = cursor, guardCount < 20 {
            e.chain.append("\(p.name) (\(p.pid))")
            cursor = p.ppid > 0 ? byPID[p.ppid] : nil
            guardCount += 1
        }
        if row.ppid == 1, !e.chain.contains(where: { $0.hasPrefix("launchd") }) { e.chain.append("launchd (1)") }

        e.executable = row.command
        let lstart = Shell.runSync("/bin/ps", ["-o", "lstart=", "-p", "\(row.pid)"], timeout: 5).out
            .trimmingCharacters(in: .whitespacesAndNewlines)
        e.started = lstart.isEmpty ? nil : lstart

        let list = Shell.runSync("/bin/launchctl", ["list"], timeout: 5).out
        for line in list.split(separator: "\n") {
            let cols = line.split(separator: "\t")
            if cols.count == 3, cols[0] == "\(row.pid)" { e.launchdLabel = String(cols[2]) }
        }

        let lsof = Shell.runSync("/usr/sbin/lsof", ["-nP", "-a", "-p", "\(row.pid)", "-iTCP", "-sTCP:LISTEN", "-Fn"], timeout: 8).out
        e.ports = Array(Set(lsof.split(separator: "\n").filter { $0.hasPrefix("n") }.map { String($0.dropFirst()) })).sorted()
        let cwd = Shell.runSync("/usr/sbin/lsof", ["-a", "-p", "\(row.pid)", "-d", "cwd", "-Fn"], timeout: 5).out
        e.workingDirectory = cwd.split(separator: "\n").first { $0.hasPrefix("n") }.map { String($0.dropFirst()) }
        let files = Shell.runSync("/usr/sbin/lsof", ["-p", "\(row.pid)", "-Ff"], timeout: 8).out
        let count = files.split(separator: "\n").filter { $0.hasPrefix("f") }.count
        e.openFiles = count > 0 ? count : nil

        // Origine
        let parent = byPID[row.ppid]
        let parentName = parent?.name ?? ""
        if ["zsh", "bash", "fish", "sh", "login", "-zsh", "-bash", "tmux"].contains(parentName) {
            e.summary = "Lancé depuis une session de terminal via \(parentName)."
        } else if parentName == "sshd" || parentName.hasPrefix("sshd") {
            e.summary = "Lancé via une session SSH distante."
        } else if row.ppid == 1 {
            e.summary = e.launchdLabel.map { "launchd le maintient en vie via \($0)." }
                ?? "Démarré par launchd, le gestionnaire de services de macOS."
        } else if let parent {
            e.summary = "Lancé par \(ProcessSampler.displayName(parent))."
        } else {
            e.summary = "Lemon n'a pas pu identifier de propriétaire clair : le processus est peut-être détaché ou masqué par les permissions."
        }

        // Signaux d'alerte
        if row.user == "root" { e.warnings.append("S'exécute en tant que root.") }
        if row.command.hasPrefix("/"), !FileManager.default.fileExists(atPath: row.command) {
            e.warnings.append("L'exécutable a été supprimé ou mis à jour pendant l'exécution.")
        }
        if row.state.contains("Z") { e.warnings.append("Processus zombie : il ne se terminera pas seul.") }
        if row.state.contains("T") { e.warnings.append("Processus suspendu.") }
        if e.ports.contains(where: { $0.hasPrefix("*:") || $0.hasPrefix("0.0.0.0") || $0.hasPrefix("[::]") }) {
            e.warnings.append("Écoute sur une interface réseau publique.")
        }
        let assertions = Shell.runSync("/usr/bin/pmset", ["-g", "assertions"], timeout: 5).out
        if assertions.contains("pid \(row.pid)(") { e.warnings.append("Empêche actuellement la mise en veille.") }
        if let started = e.started, let date = parsePSDate(started), Date().timeIntervalSince(date) > 90 * 86_400 {
            e.warnings.append("Tourne depuis plus de 90 jours.")
        }
        return e
    }

    private static func parsePSDate(_ s: String) -> Date? {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "EEE MMM d HH:mm:ss yyyy"
        return f.date(from: s.replacingOccurrences(of: "  ", with: " "))
    }

    var asText: String {
        var lines = ["Résumé : \(summary)", "Chaîne : \(chain.joined(separator: " ← "))", "Exécutable : \(executable)"]
        if let started { lines.append("Démarré : \(started)") }
        if let launchdLabel { lines.append("Service launchd : \(launchdLabel)") }
        if !ports.isEmpty { lines.append("Ports en écoute : \(ports.joined(separator: ", "))") }
        if let workingDirectory { lines.append("Dossier de travail : \(workingDirectory)") }
        warnings.forEach { lines.append("⚠︎ \($0)") }
        return lines.joined(separator: "\n")
    }
}
