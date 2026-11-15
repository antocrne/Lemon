import SwiftUI
import Observation

@Observable @MainActor
final class CleanModel {
    enum Phase { case idle, scanning, review, cleaning, done }

    var phase: Phase = .idle
    var items: [CleanItem] = []
    var selected: Set<String> = []
    var focused: CleanCategory?
    var status = ""
    var fraction: Double = 0
    var result: CleanResult?
    var hasFullDiskAccess = Permissions.hasFullDiskAccess
    private var task: Task<Void, Never>?

    var settings: LemonSettings { .shared }

    // MARK: Agrégats

    var totalFound: Int64 { items.reduce(0) { $0 + $1.size } }
    var totalSelected: Int64 { items.lazy.filter { self.selected.contains($0.id) }.reduce(0) { $0 + $1.size } }
    var selectedCount: Int { items.filter { selected.contains($0.id) }.count }

    var categories: [CleanCategory] {
        CleanCategory.allCases.filter { c in items.contains { $0.category == c } }
            .sorted { size(of: $0) > size(of: $1) }
    }

    func items(in category: CleanCategory) -> [CleanItem] {
        items.filter { $0.category == category }.sorted { $0.size > $1.size }
    }

    func size(of category: CleanCategory) -> Int64 {
        items.lazy.filter { $0.category == category }.reduce(0) { $0 + $1.size }
    }

    func selectedSize(of category: CleanCategory) -> Int64 {
        items.lazy.filter { $0.category == category && self.selected.contains($0.id) }.reduce(0) { $0 + $1.size }
    }

    func checkState(of category: CleanCategory) -> CheckState {
        let list = items(in: category).filter { $0.blockedBy == nil }
        let n = list.filter { selected.contains($0.id) }.count
        return n == 0 ? .off : (n == list.count ? .on : .mixed)
    }

    // MARK: Sélection

    func toggle(_ item: CleanItem) {
        guard item.blockedBy == nil else { return }
        if selected.contains(item.id) { selected.remove(item.id) } else { selected.insert(item.id) }
    }

    func toggle(_ category: CleanCategory) {
        let list = items(in: category).filter { $0.blockedBy == nil }
        if checkState(of: category) == .on {
            list.forEach { selected.remove($0.id) }
        } else {
            list.forEach { selected.insert($0.id) }
        }
    }

    func selectAll() { selected = Set(items.filter { $0.blockedBy == nil }.map(\.id)) }
    func clearSelection() { selected = [] }
    func restoreRecommended() { selected = Set(items.filter(\.recommended).map(\.id)) }

    func neverClean(_ item: CleanItem) {
        item.paths.forEach { settings.protect($0) }
        items.removeAll { $0.id == item.id }
        selected.remove(item.id)
    }

    // MARK: Actions

    func scan() {
        task?.cancel()
        phase = .scanning
        items = []
        selected = []
        result = nil
        fraction = 0
        status = "Recherche des caches…"
        hasFullDiskAccess = Permissions.hasFullDiskAccess
        let protected = settings.protectedPaths
        let running = RunningApps.snapshot()

        task = Task { [weak self] in
            await Task.detached(priority: .userInitiated) {
                await CleanEngine.scan(protected: protected, running: running, progress: { name, f in
                    Task { @MainActor [weak self] in
                        self?.status = name
                        self?.fraction = f
                    }
                }, found: { item in
                    Task { @MainActor [weak self] in
                        guard let self else { return }
                        self.items.append(item)
                        if item.recommended { self.selected.insert(item.id) }
                    }
                })
            }.value
            await MainActor.run { [weak self] in
                guard let self, !Task.isCancelled else { return }
                self.focused = self.categories.first
                self.phase = self.items.isEmpty ? .done : .review
                if self.items.isEmpty { self.result = CleanResult(mode: self.settings.removalMode) }
            }
        }
    }

    func cancel() {
        task?.cancel()
        phase = items.isEmpty ? .idle : .review
    }

    func clean() {
        let chosen = items.filter { selected.contains($0.id) }
        guard !chosen.isEmpty else { return }
        phase = .cleaning
        fraction = 0
        let mode = settings.removalMode
        let protected = settings.protectedPaths
        let running = RunningApps.snapshot()

        task = Task { [weak self] in
            let result = await Task.detached(priority: .userInitiated) {
                CleanEngine.clean(chosen, mode: mode, protected: protected, running: running) { name, f in
                    Task { @MainActor [weak self] in
                        self?.status = name
                        self?.fraction = f
                    }
                }
            }.value
            var final = result
            // Sans accès complet au disque, on confie la Corbeille au Finder.
            if chosen.contains(where: { $0.category == .trash }), final.issues.contains(where: { $0.path.contains("/.Trash") }) {
                let r = await Shell.run("/usr/bin/osascript", ["-e", "tell application \"Finder\" to empty trash"])
                if r.ok { final.issues.removeAll { $0.path.contains("/.Trash") } }
            }
            await MainActor.run { [weak self] in
                guard let self else { return }
                self.result = final
                self.settings.totalCleaned += final.freed
                self.settings.lastCleanDate = Date()
                self.items.removeAll { item in chosen.contains { $0.id == item.id } && !final.issues.contains { $0.path == item.detail } }
                self.selected = []
                self.phase = .done
            }
        }
    }

    func reset() {
        phase = .idle
        items = []
        selected = []
        result = nil
    }
}
