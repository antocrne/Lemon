import SwiftUI

/// Optimiser — maquette « C · Optimiser ».
struct OptimizeView: View {
    @Bindable var model: OptimizeModel

    /// Colonne gauche / droite, dans l'ordre de la maquette.
    private let columns: [[OptimizeGroup]] = [[.maintenance, .databases], [.launch, .network]]

    var body: some View {
        AgrumeScreen {
            ScreenHeader(eyebrow: eyebrow, title: headline, subtitle: subline) {
                switch model.phase {
                case .idle:
                    Button("Lancer \(model.enabled.count == 1 ? "la tâche" : "les \(model.enabled.count) tâches")") { model.run() }
                        .buttonStyle(.agrume(.primary))
                        .disabled(model.enabled.isEmpty)
                        .keyboardShortcut(.defaultAction)
                case .running:
                    ProgressView().controlSize(.small)
                case .done:
                    Button("Recommencer") { model.reset() }
                        .buttonStyle(.agrume(.primary))
                }
            }

            if model.phase == .running {
                ProportionBar(segments: [
                    ProportionSegment(id: "done", value: model.progress, color: Agrume.juice),
                    ProportionSegment(id: "rest", value: 1 - model.progress, color: Agrume.restTrack),
                ], height: 10)
                .padding(.top, 24)
            }

            quickFixes.padding(.top, 24)

            Grid(alignment: .topLeading, horizontalSpacing: 40) {
                GridRow {
                    ForEach(columns.indices, id: \.self) { i in
                        VStack(alignment: .leading, spacing: 22) {
                            ForEach(columns[i]) { group in
                                TaskGroupSection(model: model, group: group)
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .topLeading)
                    }
                }
            }
            .padding(.top, 24)
        }
    }

    private var eyebrow: String {
        switch model.phase {
        case .idle: "Optimisation · mot de passe demandé une seule fois"
        case .running: "Optimisation · \(model.completedCount + model.skippedCount + model.failedCount) sur \(model.states.count) tâches"
        case .done: "Optimisation terminée"
        }
    }

    private var headline: String {
        switch model.phase {
        case .idle:
            model.enabled.isEmpty ? "Aucune tâche choisie." : "\(Fmt.plural(model.enabled.count, "tâche")) \(model.enabled.count > 1 ? "prêtes" : "prête")."
        case .running: "On presse…"
        case .done: model.failedCount == 0 ? "Mac revitalisé." : "Optimisation terminée."
        }
    }

    private var subline: String {
        switch model.phase {
        case .idle: "Reconstruit les bases système, répare les préférences et rafraîchit le réseau."
        case .running: "Les tâches avec un cadenas attendent votre mot de passe."
        case .done: "\(model.completedCount) terminées · \(model.skippedCount) ignorées · \(model.failedCount) en échec"
        }
    }

    private var quickFixes: some View {
        Callout {
            FlowLayout(spacing: 8) {
                Text("Un élément se fige ? Relancer")
                    .font(.ui(13, .semibold))
                    .padding(.trailing, 6)
                    .frame(height: 32)
                ForEach(OptimizeCatalog.quickFixes) { fix in
                    Button(fix.title) { model.quickFix(fix) }
                        .buttonStyle(.agrume(.chip))
                        .help("Relance \(fix.title) en cas de blocage")
                }
                if let message = model.fixMessage {
                    Tag(text: message, tone: .leaf).frame(height: 32).transition(.opacity)
                }
            }
        }
    }
}

private struct TaskGroupSection: View {
    @Bindable var model: OptimizeModel
    let group: OptimizeGroup

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            SectionTitle(group.rawValue)
            ForEach(model.tasks.filter { $0.group == group }) { task in
                TaskRow(model: model, task: task)
            }
        }
    }
}

private struct TaskRow: View {
    @Bindable var model: OptimizeModel
    let task: OptimizeTask

    private var isOn: Bool { model.enabled.contains(task.id) }

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            AgrumeCheckbox(state: isOn ? .on : .off, disabled: model.phase == .running, size: 17, label: task.title) {
                model.toggle(task)
            }
            VStack(alignment: .leading, spacing: 1) {
                Text(task.title).font(.ui(14)).foregroundStyle(isOn ? Agrume.ink : Agrume.inkSoft).lineLimit(1)
                if case .finished(let outcome) = model.states[task.id] {
                    outcomeLabel(outcome)
                }
            }
            Spacer(minLength: 8)
            trailing
        }
        .frame(minHeight: 34)
        .padding(.vertical, model.states[task.id] == nil ? 0 : 4)
        .overlay(alignment: .bottom) { Hairline() }
        .contentShape(Rectangle())
        .onTapGesture { if model.phase != .running { model.toggle(task) } }
        .help(task.detail)
    }

    @ViewBuilder private var trailing: some View {
        switch model.states[task.id] {
        case .running: ProgressView().controlSize(.mini)
        case .pending: Image(systemName: "clock").font(.system(size: 12)).foregroundStyle(Agrume.inkFaint)
        case .finished(.done): Image(systemName: "checkmark").font(.system(size: 12, weight: .bold)).foregroundStyle(Agrume.leaf)
        case .finished(.skipped): Tag(text: "Ignorée")
        case .finished(.failed): Tag(text: "Échec", tone: .danger)
        case nil:
            if task.needsAdmin {
                Image(systemName: "lock").font(.system(size: 12)).foregroundStyle(Agrume.inkFaint)
                    .accessibilityLabel("Mot de passe requis")
                    .help("Demande le mot de passe administrateur")
            }
        }
    }

    private func outcomeLabel(_ outcome: TaskOutcome) -> some View {
        let (text, color): (String, Color) = switch outcome {
        case .done(let t): (t, Agrume.leaf)
        case .skipped(let t): (t, Agrume.amberInk)
        case .failed(let t): (t, Agrume.danger)
        }
        return Text(text).font(.ui(12)).foregroundStyle(color).lineLimit(2)
    }
}
