import SwiftUI
import Observation

@Observable @MainActor
final class OptimizeModel {
    enum Phase { case idle, running, done }
    enum RowState: Equatable { case pending, running, finished(TaskOutcome) }

    var phase: Phase = .idle
    var enabled: Set<String> = Set(OptimizeCatalog.tasks.filter(\.defaultOn).map(\.id))
    var states: [String: RowState] = [:]
    var fixMessage: String?

    var tasks: [OptimizeTask] { OptimizeCatalog.tasks }

    var completedCount: Int { states.values.filter { if case .finished(.done) = $0 { true } else { false } }.count }
    var skippedCount: Int { states.values.filter { if case .finished(.skipped) = $0 { true } else { false } }.count }
    var failedCount: Int { states.values.filter { if case .finished(.failed) = $0 { true } else { false } }.count }

    var progress: Double {
        guard !states.isEmpty else { return phase == .done ? 1 : 0 }
        let finished = states.values.filter { if case .finished = $0 { true } else { false } }.count
        return Double(finished) / Double(states.count)
    }

    func toggle(_ task: OptimizeTask) {
        if enabled.contains(task.id) { enabled.remove(task.id) } else { enabled.insert(task.id) }
    }

    func run() {
        let chosen = tasks.filter { enabled.contains($0.id) }
        guard !chosen.isEmpty else { return }
        phase = .running
        states = Dictionary(uniqueKeysWithValues: chosen.map { ($0.id, RowState.pending) })

        Task {
            var adminQueue: [OptimizeTask] = []
            for task in chosen {
                if let reason = task.precheck?() {
                    states[task.id] = .finished(.skipped(reason)); continue
                }
                if task.needsAdmin { adminQueue.append(task); continue }
                states[task.id] = .running
                let outcome = await task.run?() ?? .skipped("Rien à faire")
                states[task.id] = .finished(outcome)
            }
            if !adminQueue.isEmpty { await runAdmin(adminQueue) }
            LemonSettings.shared.optimizeRuns += 1
            phase = .done
        }
    }

    /// Toutes les tâches privilégiées passent par une seule demande de mot de passe.
    private func runAdmin(_ tasks: [OptimizeTask]) async {
        tasks.forEach { states[$0.id] = .running }
        let script = tasks.map { t in
            "( \(t.adminCommand!) ) >/dev/null 2>&1 && echo '@ok:\(t.id)' || echo '@ko:\(t.id)'"
        }.joined(separator: "; ")
        let result = await Shell.admin(script)
        if Shell.userCancelled(result) {
            tasks.forEach { states[$0.id] = .finished(.skipped("Accès administrateur refusé")) }
            return
        }
        for t in tasks {
            if result.out.contains("@ok:\(t.id)") { states[t.id] = .finished(.done("Terminé")) }
            else { states[t.id] = .finished(.failed(result.err.isEmpty ? "La commande a échoué" : result.err)) }
        }
    }

    func reset() {
        phase = .idle
        states = [:]
    }

    func quickFix(_ fix: OptimizeCatalog.QuickFix) {
        Task {
            let r = await Shell.run("/usr/bin/killall", [fix.process])
            withAnimation { fixMessage = r.ok ? "\(fix.title) relancé" : "\(fix.title) n'était pas actif" }
            try? await Task.sleep(for: .seconds(3))
            withAnimation { fixMessage = nil }
        }
    }
}
