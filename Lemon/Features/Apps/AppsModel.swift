import SwiftUI
import Observation

@Observable @MainActor
final class AppsModel {
    enum Segment: String, CaseIterable, Identifiable {
        case uninstall = "Désinstaller"
        case startup = "Au démarrage"
        case orphans = "Restes orphelins"
        var id: String { rawValue }
    }

    enum Sort: String, CaseIterable, Identifiable {
        case size = "Taille"
        case name = "Nom"
        case lastUsed = "Dernière utilisation"
        var id: String { rawValue }
    }

    var segment: Segment = .uninstall
    var sort: Sort = .size
    var search = ""

    var apps: [InstalledApp] = []
    var loadingApps = false
    var selectedApps: Set<String> = []

    var startupItems: [StartupItem] = []
    var loadingStartup = false

    var orphans: [Remnant] = []
    var loadingOrphans = false
    var selectedOrphans: Set<String> = []

    /// Plan de désinstallation affiché dans la feuille de confirmation.
    var plan: [UninstallPlan] = []
    var preparingPlan = false
    var showPlan = false
    var lastReport: AppInventory.UninstallReport?
    var working = false
    var toast: String?

    struct UninstallPlan: Identifiable {
        var app: InstalledApp
        var remnants: [Remnant]
        var selectedRemnants: Set<String>
        var id: String { app.id }
        var total: Int64 {
            (app.size ?? 0) + remnants.filter { selectedRemnants.contains($0.id) }.reduce(0) { $0 + $1.size }
        }
    }

    var visibleApps: [InstalledApp] {
        let filtered = search.isEmpty ? apps : apps.filter {
            $0.name.localizedCaseInsensitiveContains(search) || ($0.bundleID ?? "").localizedCaseInsensitiveContains(search)
        }
        switch sort {
        case .size: return filtered.sorted { ($0.size ?? -1) > ($1.size ?? -1) }
        case .name: return filtered
        case .lastUsed: return filtered.sorted { ($0.lastUsed ?? .distantPast) < ($1.lastUsed ?? .distantPast) }
        }
    }

    var selectedAppsSize: Int64 {
        apps.filter { selectedApps.contains($0.id) }.reduce(0) { $0 + ($1.size ?? 0) }
    }

    var totalAppsSize: Int64 { apps.reduce(0) { $0 + ($1.size ?? 0) } }

    // MARK: Chargement

    func loadIfNeeded() {
        if apps.isEmpty && !loadingApps { loadApps() }
    }

    func loadApps() {
        loadingApps = true
        Task {
            let list = await Task.detached(priority: .userInitiated) { AppInventory.scan() }.value
            apps = list
            selectedApps = selectedApps.filter { id in list.contains { $0.id == id } }
            loadingApps = false
            await withTaskGroup(of: (String, Int64).self) { group in
                var next = 0
                while next < min(6, list.count) {
                    let app = list[next]
                    group.addTask { (app.id, DiskUsage.allocatedSize(app.path)) }
                    next += 1
                }
                while let (id, size) = await group.next() {
                    if let i = apps.firstIndex(where: { $0.id == id }) { apps[i].size = size }
                    if next < list.count {
                        let app = list[next]
                        group.addTask { (app.id, DiskUsage.allocatedSize(app.path)) }
                        next += 1
                    }
                }
            }
        }
    }

    func loadStartup() {
        loadingStartup = true
        Task {
            startupItems = await Task.detached { StartupScanner.scan() }.value
            loadingStartup = false
        }
    }

    func loadOrphans() {
        loadingOrphans = true
        let ids = Set(apps.compactMap(\.bundleID))
        Task {
            if apps.isEmpty {
                let list = await Task.detached { AppInventory.scan() }.value
                apps = list
            }
            let installed = Set(apps.compactMap(\.bundleID)).union(ids)
            orphans = await Task.detached { OrphanScanner.scan(installedIDs: installed) }.value
            selectedOrphans = []
            loadingOrphans = false
        }
    }

    // MARK: Désinstallation

    func toggle(_ app: InstalledApp) {
        guard !app.isProtected else { return }
        if selectedApps.contains(app.id) { selectedApps.remove(app.id) } else { selectedApps.insert(app.id) }
    }

    func prepareUninstall() {
        let chosen = apps.filter { selectedApps.contains($0.id) }
        guard !chosen.isEmpty else { return }
        preparingPlan = true
        Task {
            var plans: [UninstallPlan] = []
            for app in chosen {
                var a = app
                if a.size == nil { a.size = await Task.detached { DiskUsage.allocatedSize(app.path) }.value }
                let remnants = await Task.detached { AppInventory.remnants(for: app) }.value
                plans.append(UninstallPlan(app: a, remnants: remnants, selectedRemnants: Set(remnants.map(\.id))))
            }
            plan = plans
            preparingPlan = false
            showPlan = true
        }
    }

    func runUninstall() {
        let plans = plan
        showPlan = false
        working = true
        Task {
            var total = AppInventory.UninstallReport()
            for p in plans {
                let r = await AppInventory.uninstall(p.app, remnants: p.remnants.filter { p.selectedRemnants.contains($0.id) })
                total.freed += r.freed
                total.removedApps += r.removedApps
                total.failures += r.failures
            }
            lastReport = total
            LemonSettings.shared.appsRemoved += total.removedApps.count
            apps.removeAll { app in total.removedApps.contains(app.name) && plans.contains { $0.app.id == app.id } }
            selectedApps = []
            working = false
            flash(total.failures.isEmpty
                  ? "\(Fmt.plural(total.removedApps.count, "app supprimée", "apps supprimées")) · \(Fmt.bytes(total.freed)) à la Corbeille"
                  : "\(total.failures.count) éléments n'ont pas pu être supprimés")
        }
    }

    // MARK: Démarrage & restes

    func removeStartup(_ item: StartupItem) {
        Task {
            if let error = await StartupScanner.remove(item) {
                flash("Impossible de retirer \(item.displayName) : \(error)")
            } else {
                startupItems.removeAll { $0.id == item.id }
                flash("\(item.displayName) ne se lancera plus au démarrage")
            }
        }
    }

    func removeOrphans() {
        let chosen = orphans.filter { selectedOrphans.contains($0.id) }
        Task {
            var freed: Int64 = 0
            var failed = 0
            for r in chosen {
                if FileRemover.remove(r.path, mode: .trash) == nil { freed += r.size } else { failed += 1 }
            }
            orphans.removeAll { r in chosen.contains { $0.id == r.id } && !DiskUsage.exists(r.path) }
            selectedOrphans = []
            flash("\(Fmt.bytes(freed)) de restes à la Corbeille" + (failed > 0 ? " · \(failed) échecs" : ""))
        }
    }

    func flash(_ text: String) {
        withAnimation { toast = text }
        Task {
            try? await Task.sleep(for: .seconds(4))
            withAnimation { if toast == text { toast = nil } }
        }
    }
}
