import SwiftUI
import Observation

@Observable @MainActor
final class AnalyzeModel {
    var trail: [String] = [homePath]
    var entries: [DiskEntry] = []
    var isScanning = false
    var showHidden = false
    var highlighted: String?
    var pendingTrash: DiskEntry?
    var error: String?
    var lastScanned: [String: Date] = [:]

    @ObservationIgnored private var cache: [String: [DiskEntry]] = [:]
    @ObservationIgnored private var task: Task<Void, Never>?

    var current: String { trail.last ?? homePath }
    var currentTotal: Int64 { entries.reduce(0) { $0 + $1.size } }
    var unsizedCount: Int { entries.filter { !$0.sized }.count }

    var kindBreakdown: [(kind: FileKind, size: Int64)] {
        Dictionary(grouping: entries, by: \.kind)
            .map { ($0.key, $0.value.reduce(0) { $0 + $1.size }) }
            .filter { $0.1 > 0 }
            .sorted { $0.1 > $1.1 }
    }

    func start() {
        if entries.isEmpty && !isScanning { load() }
    }

    func open(_ entry: DiskEntry) {
        guard entry.isDirectory else { highlighted = entry.id; return }
        trail.append(entry.path)
        load()
    }

    /// Clic simple : ouvre un dossier, sélectionne un fichier.
    func activate(_ entry: DiskEntry) {
        if entry.isDirectory { open(entry) } else { highlighted = entry.id }
    }

    func jump(to index: Int) {
        guard index < trail.count else { return }
        trail = Array(trail.prefix(index + 1))
        load()
    }

    func up() {
        if trail.count > 1 { trail.removeLast(); load() }
        else if current != "/" { trail = ["/"]; load() }
    }

    func choose(_ path: String) {
        trail = [path]
        cache = [:]
        load()
    }

    func load(force: Bool = false) {
        task?.cancel()
        highlighted = nil
        error = nil
        let dir = current
        if !force, let cached = cache[dir] {
            entries = cached
            isScanning = false
            return
        }
        let hidden = showHidden
        isScanning = true
        task = Task { [weak self] in
            let listing = await Task.detached { DiskScanner.list(dir, includeHidden: hidden) }.value
            guard let self, !Task.isCancelled else { return }
            if listing.isEmpty && (try? FileManager.default.contentsOfDirectory(atPath: dir)) == nil {
                self.error = "Aucun élément lisible. Vérifiez l'accès complet au disque dans Réglages Système."
            }
            self.entries = listing.sorted { $0.size > $1.size }
            let dirs = listing.filter { !$0.sized }
            await withTaskGroup(of: (String, Int64).self) { group in
                var next = 0
                while next < min(6, dirs.count) {
                    let d = dirs[next]
                    group.addTask { (d.id, DiskUsage.allocatedSize(d.path, isCancelled: { Task.isCancelled })) }
                    next += 1
                }
                while let (id, size) = await group.next() {
                    if Task.isCancelled { group.cancelAll(); break }
                    if let i = self.entries.firstIndex(where: { $0.id == id }) {
                        self.entries[i].size = size
                        self.entries[i].sized = true
                    }
                    self.entries.sort { $0.size > $1.size }
                    if next < dirs.count {
                        let d = dirs[next]
                        group.addTask { (d.id, DiskUsage.allocatedSize(d.path, isCancelled: { Task.isCancelled })) }
                        next += 1
                    }
                }
            }
            guard !Task.isCancelled else { return }
            self.cache[dir] = self.entries
            self.lastScanned[dir] = Date()
            self.isScanning = false
        }
    }

    func toggleHidden() {
        showHidden.toggle()
        cache = [:]
        load()
    }

    func moveToTrash(_ entry: DiskEntry) {
        guard Safety.isRemovable(entry.path) else {
            error = "Lemon ne déplace pas ce dossier : c'est un dossier système ou personnel de premier niveau."
            return
        }
        if let failure = FileRemover.remove(entry.path, mode: .trash) {
            error = "Impossible de déplacer « \(entry.name) » : \(failure.rawValue)."
            return
        }
        entries.removeAll { $0.id == entry.id }
        cache[current] = entries
        // Les dossiers parents en cache perdent la même taille.
        for (index, ancestor) in trail.dropLast().enumerated() {
            let child = trail[index + 1]
            if var list = cache[ancestor], let i = list.firstIndex(where: { $0.id == child }) {
                list[i].size = max(0, list[i].size - entry.size)
                cache[ancestor] = list.sorted { $0.size > $1.size }
            }
        }
    }
}
