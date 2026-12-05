import SwiftUI

struct OptimizeView: View {
    @Bindable var model: OptimizeModel

    var body: some View {
        ScreenScroll {
            hero
            quickFixes
            ForEach(OptimizeGroup.allCases) { group in
                let tasks = model.tasks.filter { $0.group == group }
                Card(padding: 0) {
                    VStack(alignment: .leading, spacing: 0) {
                        HStack(spacing: 10) {
                            IconChip(symbol: group.symbol, tint: Citrus.leaf, size: 26)
                            Text(group.rawValue).font(.rounded(14, .bold)).foregroundStyle(Citrus.ink)
                        }
                        .padding(.horizontal, 16).padding(.vertical, 12)
                        Divider().overlay(Citrus.line)
                        ForEach(tasks) { task in
                            TaskRow(model: model, task: task)
                            if task.id != tasks.last?.id { Divider().overlay(Citrus.line).padding(.leading, 46) }
                        }
                    }
                }
            }
        }
    }

    private var hero: some View {
        HeroPanel {
            HStack(spacing: 28) {
                SliceGauge(progress: model.progress, tint: model.phase == .done ? Citrus.leaf : Citrus.lime,
                           spinning: model.phase == .running)
                    .frame(width: 140, height: 140)
                VStack(alignment: .leading, spacing: 8) {
                    Text("OPTIMISATION").font(.rounded(12, .bold)).tracking(1).foregroundStyle(Citrus.leafDeep)
                    Text(headline).font(.rounded(30, .bold)).foregroundStyle(Citrus.ink)
                    Text(subline).font(.rounded(14)).foregroundStyle(Citrus.inkSoft)
                    HStack(spacing: 10) {
                        switch model.phase {
                        case .idle:
                            Button { model.run() } label: {
                                Label("Optimiser · \(model.enabled.count) tâches", systemImage: "bolt.fill")
                            }
                            .buttonStyle(.zest)
                            .disabled(model.enabled.isEmpty)
                            .keyboardShortcut(.defaultAction)
                        case .running:
                            ProgressView().controlSize(.small)
                        case .done:
                            Button { model.reset() } label: { Label("Recommencer", systemImage: "arrow.counterclockwise") }
                                .buttonStyle(.zest)
                        }
                    }
                    .padding(.top, 6)
                }
                Spacer()
            }
        }
    }

    private var headline: String {
        switch model.phase {
        case .idle: "Un coup de zeste"
        case .running: "Optimisation en cours…"
        case .done: model.failedCount == 0 ? "Mac revitalisé" : "Optimisation terminée"
        }
    }

    private var subline: String {
        switch model.phase {
        case .idle: "Reconstruit les bases système, répare les préférences et rafraîchit le réseau. Les tâches avec un cadenas demandent votre mot de passe une seule fois."
        case .running: "\(model.completedCount + model.skippedCount + model.failedCount) / \(model.states.count) tâches"
        case .done: "\(model.completedCount) terminées · \(model.skippedCount) ignorées · \(model.failedCount) en échec"
        }
    }

    private var quickFixes: some View {
        Card {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    SectionLabel(text: "Réparations express")
                    if let message = model.fixMessage {
                        Pill(text: message, tint: Citrus.leaf, symbol: "checkmark").transition(.opacity)
                    }
                }
                Text("Un élément de macOS se fige ? Relancez-le d'un clic.")
                    .font(.rounded(12.5)).foregroundStyle(Citrus.inkSoft)
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 140), spacing: 10)], spacing: 10) {
                    ForEach(OptimizeCatalog.quickFixes) { fix in
                        Button { model.quickFix(fix) } label: {
                            HStack(spacing: 8) {
                                Image(systemName: fix.symbol).frame(width: 18)
                                Text(fix.title).lineLimit(1)
                                Spacer(minLength: 0)
                            }
                            .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.zest(.secondary, compact: true))
                    }
                }
            }
        }
    }
}

private struct TaskRow: View {
    @Bindable var model: OptimizeModel
    let task: OptimizeTask

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            LemonCheckbox(state: model.enabled.contains(task.id) ? .on : .off, disabled: model.phase == .running) {
                model.toggle(task)
            }
            .padding(.top, 1)
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(task.title).font(.rounded(13.5, .semibold)).foregroundStyle(Citrus.ink)
                    if task.needsAdmin {
                        Image(systemName: "lock.fill").font(.system(size: 10)).foregroundStyle(Citrus.inkFaint)
                            .help("Demande le mot de passe administrateur")
                    }
                }
                Text(task.detail).font(.rounded(12)).foregroundStyle(Citrus.inkSoft).fixedSize(horizontal: false, vertical: true)
                if case .finished(let outcome) = model.states[task.id] {
                    outcomeLabel(outcome)
                }
            }
            Spacer()
            stateIcon
        }
        .padding(.horizontal, 16).padding(.vertical, 11)
        .contentShape(Rectangle())
        .onTapGesture { if model.phase != .running { model.toggle(task) } }
    }

    @ViewBuilder private var stateIcon: some View {
        switch model.states[task.id] {
        case .running: ProgressView().controlSize(.small)
        case .pending: Image(systemName: "clock").foregroundStyle(Citrus.inkFaint)
        case .finished(.done): Image(systemName: "checkmark.circle.fill").foregroundStyle(Citrus.leaf)
        case .finished(.skipped): Image(systemName: "arrow.uturn.right.circle").foregroundStyle(Citrus.kumquat)
        case .finished(.failed): Image(systemName: "xmark.circle.fill").foregroundStyle(Citrus.bloodOrange)
        case nil: EmptyView()
        }
    }

    private func outcomeLabel(_ outcome: TaskOutcome) -> some View {
        let (text, color): (String, Color) = switch outcome {
        case .done(let t): (t, Citrus.leaf)
        case .skipped(let t): (t, Citrus.kumquat)
        case .failed(let t): (t, Citrus.bloodOrange)
        }
        return Text(text).font(.rounded(11.5, .medium)).foregroundStyle(color.deep).lineLimit(2)
    }
}
