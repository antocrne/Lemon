import SwiftUI
import AppKit

// Versions rondes des écrans, affichées dans le cœur de la fenêtre Citron.
// Mise en page pensée pour un disque : éléments étroits en haut et en bas, larges au milieu.

struct CitronScreen: View {
    let section: AppSection
    private let models = LemonModels.shared

    var body: some View {
        switch section {
        case .clean: CitronClean(model: models.clean)
        case .apps: CitronApps(model: models.apps)
        case .optimize: CitronOptimize(model: models.optimize)
        case .analyze: CitronAnalyze(model: models.analyze)
        case .status: CitronStatus()
        case .speed: CitronSpeed(model: models.speed)
        case .doctor: CitronDoctor(model: models.doctor)
        }
    }
}

// MARK: - Briques

/// Gabarit d'un écran rond : sur-titre, contenu, actions.
private struct CitronPage<Content: View, Actions: View>: View {
    let eyebrow: String
    @ViewBuilder var content: Content
    @ViewBuilder var actions: Actions

    var body: some View {
        VStack(spacing: 0) {
            Text(eyebrow)
                .font(.ui(11, .semibold))
                .tracking(0.8)
                .textCase(.uppercase)
                .foregroundStyle(Agrume.inkMuted)
                .lineLimit(1)
                .frame(maxWidth: 230)
                .padding(.top, 42)
            Spacer(minLength: 6)
            VStack(spacing: 10) { content }
                .frame(maxWidth: 300)
            Spacer(minLength: 6)
            HStack(spacing: 8) { actions }
                .frame(maxWidth: 260)
                .padding(.bottom, 36)
        }
        .frame(width: CitronView.heart * 2, height: CitronView.heart * 2)
        .foregroundStyle(Agrume.ink)
    }
}

extension CitronPage where Actions == EmptyView {
    init(eyebrow: String, @ViewBuilder content: () -> Content) {
        self.init(eyebrow: eyebrow, content: content, actions: { EmptyView() })
    }
}

/// Grand chiffre et sa légende.
private struct CitronFigure: View {
    let value: String
    let caption: String
    var size: CGFloat = 44

    var body: some View {
        VStack(spacing: 0) {
            Text(value)
                .font(.display(size: size, weight: 800))
                .tracking(-size * 0.025)
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.5)
                .contentTransition(.numericText())
            Text(caption)
                .font(.ui(12))
                .foregroundStyle(Agrume.inkMuted)
                .lineLimit(1)
        }
    }
}

/// Avancement en quartiers de citron.
private struct CitronProgress: View {
    let fraction: Double
    var label: String?
    /// Diamètre extérieur ; l'anneau garde la même épaisseur, le centre s'élargit.
    var size: CGFloat = 196
    private let ring: CGFloat = 16
    private let inset: CGFloat = 5

    var body: some View {
        let inner = size - 2 * (ring + inset)
        ZStack {
            Circle().fill(Agrume.pulpSoft)
            WedgesShape(progress: fraction, innerRatio: 1 - ring / (size / 2 - inset))
                .fill(Agrume.juice)
                .padding(inset)
            Circle().fill(Agrume.paper).frame(width: inner, height: inner)
            Text(label ?? Fmt.percent(fraction))
                .font(.display(size: 24, weight: 800))
                .tracking(-0.5)
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                // Marge franche entre le chiffre et l'anneau.
                .frame(width: inner - 36)
        }
        .frame(width: size, height: size)
        .animation(.easeOut(duration: 0.3), value: fraction)
    }
}

/// Liste défilante aux bords adoucis, pour ne pas couper net dans le cercle.
private struct CitronList<Content: View>: View {
    var height: CGFloat
    @ViewBuilder var content: Content

    var body: some View {
        ScrollView {
            LazyVStack(spacing: 0) { content }
                .padding(.vertical, 6)
        }
        .scrollIndicators(.never)
        .frame(width: 290, height: height)
        .mask(LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .black, location: 0.08),
                                     .init(color: .black, location: 0.92), .init(color: .clear, location: 1)],
                             startPoint: .top, endPoint: .bottom))
    }
}

private func levelColor(_ level: DoctorRow.Level) -> Color {
    switch level {
    case .ok: Agrume.leaf
    case .warn: Agrume.amber
    case .bad: Agrume.danger
    case .info: Agrume.inkFaint
    }
}

// MARK: - Nettoyer

private struct CitronClean: View {
    @Bindable var model: CleanModel
    @Environment(SystemMonitor.self) private var monitor
    @Environment(LemonSettings.self) private var settings

    var body: some View {
        switch model.phase {
        case .idle:
            CitronPage(eyebrow: "Nettoyer") {
                CitronFigure(value: Fmt.bytes(monitor.disk.available), caption: "libres sur le disque", size: 50)
                if settings.totalCleaned > 0 {
                    Text("\(Fmt.bytes(settings.totalCleaned)) déjà pressés")
                        .font(.ui(12, .semibold)).foregroundStyle(Agrume.leaf)
                } else {
                    Text("Caches, journaux et restes d'apps.\nRien ne part sans vous.")
                        .font(.ui(12)).foregroundStyle(Agrume.inkSoft).multilineTextAlignment(.center)
                }
            } actions: {
                Button("Analyser mon Mac") { model.scan() }
                    .buttonStyle(.agrume(.primary, .small))
                    .keyboardShortcut(.defaultAction)
            }

        case .scanning, .cleaning:
            CitronPage(eyebrow: model.phase == .scanning ? "Analyse" : "Pressage") {
                CitronProgress(fraction: model.fraction)
                Text(model.status)
                    .font(.ui(11)).foregroundStyle(Agrume.inkMuted)
                    .lineLimit(1).truncationMode(.middle)
                    .frame(maxWidth: 240)
                if model.phase == .scanning, model.totalFound > 0 {
                    Text("\(Fmt.bytes(model.totalFound)) trouvés").font(.ui(12, .semibold))
                }
            } actions: {
                if model.phase == .scanning {
                    Button("Annuler") { model.cancel() }.buttonStyle(.agrume(.secondary, .mini))
                }
            }

        case .review:
            CitronPage(eyebrow: "À presser") {
                CitronFigure(value: Fmt.bytes(model.totalSelected), caption: "sélectionnés sur \(Fmt.bytes(model.totalFound))", size: 40)
                CitronList(height: 132) {
                    ForEach(model.categories) { category in
                        HStack(spacing: 8) {
                            AgrumeCheckbox(state: model.checkState(of: category), size: 16, label: category.title) {
                                model.toggle(category)
                            }
                            Image(systemName: category.symbol).font(.system(size: 12)).foregroundStyle(Agrume.inkSoft).frame(width: 16)
                            Text(category.title).font(.ui(12)).lineLimit(1)
                            Spacer(minLength: 4)
                            Text(Fmt.bytes(model.size(of: category))).font(.ui(12, .semibold)).monospacedDigit()
                        }
                        .frame(height: 28)
                        .contentShape(Rectangle())
                        .onTapGesture { model.toggle(category) }
                    }
                }
            } actions: {
                Button("Annuler") { model.reset() }.buttonStyle(.agrume(.secondary, .mini))
                Button("Presser") { model.clean() }
                    .buttonStyle(.agrume(.primary, .mini))
                    .disabled(model.selectedCount == 0)
                    .keyboardShortcut(.defaultAction)
            }

        case .done:
            CitronPage(eyebrow: "Terminé") {
                CitronFigure(value: Fmt.bytes(model.result?.freed ?? 0), caption: "pressés", size: 50)
                    .foregroundStyle(Agrume.leaf)
                if let n = model.result?.issues.count, n > 0 {
                    Text("\(Fmt.plural(n, "élément ignoré", "éléments ignorés")) (apps ouvertes, permissions)")
                        .font(.ui(11)).foregroundStyle(Agrume.inkMuted)
                        .multilineTextAlignment(.center).frame(maxWidth: 240)
                }
            } actions: {
                Button("Terminé") { model.reset() }.buttonStyle(.agrume(.secondary, .mini))
            }
        }
    }
}

// MARK: - Applications

private struct CitronApps: View {
    @Bindable var model: AppsModel

    private var bySize: [InstalledApp] {
        model.apps.sorted { ($0.size ?? -1) > ($1.size ?? -1) }
    }

    var body: some View {
        Group {
            if model.showPlan {
                let total = model.plan.reduce(0) { $0 + $1.total }
                CitronPage(eyebrow: "Désinstaller") {
                    CitronFigure(value: Fmt.bytes(total), caption: "iront à la Corbeille", size: 40)
                    Text(model.plan.map(\.app.name).joined(separator: ", "))
                        .font(.ui(12, .semibold)).multilineTextAlignment(.center).lineLimit(3)
                        .frame(maxWidth: 260)
                    Text("Avec leurs préférences, caches et restes.")
                        .font(.ui(11)).foregroundStyle(Agrume.inkMuted)
                } actions: {
                    Button("Annuler") { model.showPlan = false }.buttonStyle(.agrume(.secondary, .mini))
                    Button("Désinstaller") { model.runUninstall() }.buttonStyle(.agrume(.danger, .mini))
                }
            } else {
                CitronPage(eyebrow: "Applications") {
                    if model.apps.isEmpty {
                        ProgressView().controlSize(.small)
                        Text("Inventaire des apps…").font(.ui(12)).foregroundStyle(Agrume.inkMuted)
                    } else {
                        Text("\(Fmt.plural(model.apps.count, "app")) · \(Fmt.bytes(model.totalAppsSize))")
                            .font(.ui(12, .semibold)).foregroundStyle(Agrume.inkSoft)
                        CitronList(height: 190) {
                            ForEach(bySize) { app in row(app) }
                        }
                    }
                    if let toast = model.toast {
                        Text(toast).font(.ui(11, .semibold)).foregroundStyle(Agrume.leaf).lineLimit(1)
                    }
                } actions: {
                    if model.working || model.preparingPlan {
                        ProgressView().controlSize(.small)
                    } else {
                        if model.selectedApps.isEmpty {
                            Text("Cochez les apps à désinstaller").font(.ui(12)).foregroundStyle(Agrume.inkMuted)
                        } else {
                            Button("Désinstaller · \(Fmt.bytes(model.selectedAppsSize))") { model.prepareUninstall() }
                                .buttonStyle(.agrume(.primary, .mini))
                        }
                    }
                }
            }
        }
        .onAppear { model.loadIfNeeded() }
    }

    private func row(_ app: InstalledApp) -> some View {
        HStack(spacing: 8) {
            AgrumeCheckbox(state: model.selectedApps.contains(app.id) ? .on : .off,
                           disabled: app.isProtected, size: 16, label: app.name) { model.toggle(app) }
            Image(nsImage: NSWorkspace.shared.icon(forFile: app.path)).resizable().frame(width: 20, height: 20)
            Text(app.name).font(.ui(12)).lineLimit(1)
            Spacer(minLength: 4)
            Text(app.size.map(Fmt.bytes) ?? "…").font(.ui(12, .semibold)).monospacedDigit()
                .foregroundStyle(app.size == nil ? Agrume.inkFaint : Agrume.ink)
        }
        .frame(height: 30)
        .opacity(app.isProtected ? 0.5 : 1)
        .contentShape(Rectangle())
        .onTapGesture { model.toggle(app) }
        .help(app.isProtected ? "App système : Lemon ne la supprime pas." : app.path)
    }
}

// MARK: - Optimiser

private struct CitronOptimize: View {
    @Bindable var model: OptimizeModel

    var body: some View {
        CitronPage(eyebrow: "Optimiser") {
            switch model.phase {
            case .idle:
                Text("\(Fmt.plural(model.enabled.count, "tâche choisie", "tâches choisies"))")
                    .font(.ui(12, .semibold)).foregroundStyle(Agrume.inkSoft)
                CitronList(height: 200) {
                    ForEach(model.tasks) { task in
                        HStack(spacing: 8) {
                            AgrumeCheckbox(state: model.enabled.contains(task.id) ? .on : .off, size: 16, label: task.title) {
                                model.toggle(task)
                            }
                            Text(task.title).font(.ui(12)).lineLimit(1)
                            Spacer(minLength: 4)
                            if task.needsAdmin {
                                Image(systemName: "lock.fill").font(.system(size: 10)).foregroundStyle(Agrume.inkFaint)
                                    .help("Demande votre mot de passe")
                            }
                        }
                        .frame(height: 28)
                        .contentShape(Rectangle())
                        .onTapGesture { model.toggle(task) }
                        .help(task.detail)
                    }
                }
            case .running, .done:
                if model.phase == .done {
                    CitronFigure(value: "\(model.completedCount)",
                                 caption: "faites · \(model.skippedCount) ignorées · \(model.failedCount) échecs", size: 40)
                } else {
                    CitronProgress(fraction: model.progress, size: 132)
                }
                CitronList(height: model.phase == .done ? 150 : 110) {
                    ForEach(model.tasks.filter { model.states[$0.id] != nil }) { task in
                        HStack(spacing: 8) {
                            stateIcon(model.states[task.id] ?? .pending).frame(width: 16)
                            Text(task.title).font(.ui(12)).lineLimit(1)
                            Spacer(minLength: 0)
                        }
                        .frame(height: 26)
                        .help(outcomeText(model.states[task.id]))
                    }
                }
            }
        } actions: {
            switch model.phase {
            case .idle:
                Button("Optimiser") { model.run() }
                    .buttonStyle(.agrume(.primary, .mini))
                    .disabled(model.enabled.isEmpty)
            case .running:
                Text("En cours…").font(.ui(12)).foregroundStyle(Agrume.inkMuted)
            case .done:
                Button("Recommencer") { model.reset() }.buttonStyle(.agrume(.secondary, .mini))
            }
        }
    }

    @ViewBuilder private func stateIcon(_ state: OptimizeModel.RowState) -> some View {
        switch state {
        case .pending: Image(systemName: "circle").foregroundStyle(Agrume.inkFaint)
        case .running: ProgressView().controlSize(.mini)
        case .finished(.done): Image(systemName: "checkmark.circle.fill").foregroundStyle(Agrume.leaf)
        case .finished(.skipped): Image(systemName: "minus.circle").foregroundStyle(Agrume.inkMuted)
        case .finished(.failed): Image(systemName: "xmark.circle.fill").foregroundStyle(Agrume.danger)
        }
    }

    private func outcomeText(_ state: OptimizeModel.RowState?) -> String {
        switch state {
        case .finished(.done(let s)), .finished(.skipped(let s)), .finished(.failed(let s)): s
        default: ""
        }
    }
}

// MARK: - Espace disque

private struct CitronAnalyze: View {
    @Bindable var model: AnalyzeModel

    private var folderName: String {
        model.current == homePath ? "Dossier personnel"
            : model.current == "/" ? "Disque" : (model.current as NSString).lastPathComponent
    }

    var body: some View {
        CitronPage(eyebrow: "Espace disque") {
            HStack(spacing: 8) {
                Button { model.up() } label: { Image(systemName: "chevron.left") }
                    .buttonStyle(.agrume(.chip, .mini))
                    .disabled(model.current == "/")
                    .help("Dossier parent")
                VStack(alignment: .leading, spacing: 0) {
                    Text(folderName).font(.display(size: 18, weight: 700)).lineLimit(1)
                    Text(Fmt.bytes(model.currentTotal)).font(.ui(11)).monospacedDigit().foregroundStyle(Agrume.inkMuted)
                }
                Spacer(minLength: 0)
                if model.isScanning { ProgressView().controlSize(.small) }
            }
            .frame(width: 290)
            if let error = model.error {
                Text(error).font(.ui(11)).foregroundStyle(Agrume.amber).multilineTextAlignment(.center).frame(maxWidth: 260)
            }
            CitronList(height: 190) {
                ForEach(model.entries.prefix(80)) { entry in row(entry) }
            }
        } actions: {
            Button("Afficher dans le Finder") {
                NSWorkspace.shared.selectFile(nil, inFileViewerRootedAtPath: model.current)
            }
            .buttonStyle(.agrume(.secondary, .mini))
        }
        .onAppear { model.start() }
    }

    private func row(_ entry: DiskEntry) -> some View {
        let share = model.currentTotal > 0 ? Double(entry.size) / Double(model.currentTotal) : 0
        return HStack(spacing: 8) {
            Image(systemName: entry.isDirectory ? "folder.fill" : "doc")
                .font(.system(size: 12)).foregroundStyle(entry.isDirectory ? Agrume.juice : Agrume.inkFaint).frame(width: 16)
            VStack(alignment: .leading, spacing: 3) {
                Text(entry.name).font(.ui(12)).lineLimit(1)
                ThinGauge(value: share, fill: Agrume.juice, track: Agrume.restTrack)
            }
            Text(entry.sized ? Fmt.bytes(entry.size) : "…").font(.ui(12, .semibold)).monospacedDigit()
                .frame(width: 66, alignment: .trailing)
            Image(systemName: "chevron.right").font(.system(size: 9, weight: .semibold))
                .foregroundStyle(entry.isDirectory ? Agrume.inkFaint : .clear)
        }
        .frame(height: 34)
        .contentShape(Rectangle())
        .onTapGesture { model.activate(entry) }
        .contextMenu {
            Button("Afficher dans le Finder") { NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: entry.path)]) }
        }
    }
}

// MARK: - Moniteur

private struct CitronStatus: View {
    @Environment(SystemMonitor.self) private var monitor
    @State private var fans = FanController.shared

    var body: some View {
        CitronPage(eyebrow: "Moniteur") {
            HStack(spacing: 12) {
                ring("Processeur", monitor.cpu)
                ring("Mémoire", monitor.memory.usedFraction)
                ring("Disque", monitor.disk.usedFraction)
                if let b = monitor.battery {
                    ring(b.isCharging ? "En charge" : "Batterie", b.level, warning: !b.isCharging && b.level < 0.2)
                }
            }
            HStack(spacing: 14) {
                Label(Fmt.rate(monitor.network.downRate), systemImage: "arrow.down")
                Label(Fmt.rate(monitor.network.upRate), systemImage: "arrow.up").foregroundStyle(Agrume.inkSoft)
            }
            .font(.ui(12, .medium))
            .monospacedDigit()
            if fans.isSupported || monitor.thermal.cpu != nil {
                VStack(spacing: 6) {
                    HStack(spacing: 6) {
                        if let t = monitor.thermal.cpu {
                            Image(systemName: "thermometer.medium").foregroundStyle(Agrume.inkSoft)
                            Text(Fmt.temperature(t)).foregroundStyle(ThermalLevel.tint(t))
                        }
                        Spacer(minLength: 8)
                        if fans.isSupported {
                            Image(systemName: "fan").foregroundStyle(Agrume.inkSoft)
                            Text(fans.fans.allSatisfy { $0.actual < 1 } ? FanController.rpm(0) : fans.summary)
                                .lineLimit(1).minimumScaleFactor(0.8)
                        }
                    }
                    .font(.ui(12, .semibold))
                    .monospacedDigit()
                    if fans.isSupported {
                        FanModePicker(compact: true)
                    }
                    if let message = fans.message {
                        Text(message).font(.ui(10.5)).foregroundStyle(Agrume.amberInk)
                            .multilineTextAlignment(.center).lineLimit(2)
                    }
                }
                .frame(width: 260)
            }
            VStack(spacing: 0) {
                ForEach(monitor.processes.sorted { $0.cpu > $1.cpu }.prefix(2)) { row in
                    HStack(spacing: 8) {
                        if let icon = ProcessSampler.icon(row) { Image(nsImage: icon).resizable().frame(width: 16, height: 16) }
                        else { Image(systemName: "gearshape").frame(width: 16).foregroundStyle(Agrume.inkFaint) }
                        Text(ProcessSampler.displayName(row)).font(.ui(12)).lineLimit(1)
                        Spacer(minLength: 4)
                        Text(String(format: "%.0f %%", row.cpu)).font(.ui(12, .semibold)).monospacedDigit()
                    }
                    .frame(height: 24)
                }
            }
            .frame(width: 230)
        }
        .onAppear { monitor.requestProcesses(true) }
        .onDisappear { monitor.requestProcesses(false) }
    }

    private func ring(_ title: String, _ value: Double, warning: Bool = false) -> some View {
        VStack(spacing: 5) {
            ZStack {
                Circle().stroke(Agrume.restTrack, lineWidth: 5)
                Circle().trim(from: 0, to: min(max(value, 0), 1))
                    .stroke(warning ? Agrume.warnBar : Agrume.ink, style: StrokeStyle(lineWidth: 5, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                Text(Fmt.percent(value)).font(.ui(12, .bold)).monospacedDigit()
            }
            .frame(width: 54, height: 54)
            .animation(.easeOut(duration: 0.4), value: value)
            Text(title).font(.ui(10, .medium)).foregroundStyle(Agrume.inkMuted).lineLimit(1)
        }
    }
}

// MARK: - Connexion

private struct CitronSpeed: View {
    @Bindable var model: SpeedTestModel

    var body: some View {
        if model.isRunning {
            CitronPage(eyebrow: phaseTitle) {
                CitronProgress(fraction: model.progress, label: model.phase == .connecting ? "…" : Fmt.bitrate(current))
                HStack(spacing: 14) {
                    Label(Fmt.bitrate(model.liveDown), systemImage: "arrow.down")
                    Label(Fmt.bitrate(model.liveUp), systemImage: "arrow.up").foregroundStyle(Agrume.inkSoft)
                }
                .font(.ui(12, .medium)).monospacedDigit()
            } actions: {
                Button("Annuler") { model.cancel() }.buttonStyle(.agrume(.secondary, .mini))
            }
        } else {
            CitronPage(eyebrow: "Connexion") {
                if let last = model.last {
                    HStack(spacing: 22) {
                        CitronFigure(value: Fmt.bitrate(last.download), caption: "↓ réception", size: 30)
                        CitronFigure(value: Fmt.bitrate(last.upload), caption: "↑ envoi", size: 30)
                    }
                    Text([last.responsiveness.map { "Réactivité \($0.title.lowercased())" }, Fmt.relative(last.date)]
                        .compactMap { $0 }.joined(separator: " · "))
                        .font(.ui(11)).foregroundStyle(Agrume.inkMuted)
                } else {
                    Image(systemName: "speedometer").font(.system(size: 40, weight: .light)).foregroundStyle(Agrume.juice)
                    Text("Mesurez le débit et la réactivité\nde votre connexion.")
                        .font(.ui(12)).foregroundStyle(Agrume.inkSoft).multilineTextAlignment(.center)
                }
                if case .failed(let message) = model.phase {
                    Text(message).font(.ui(11)).foregroundStyle(Agrume.danger)
                        .multilineTextAlignment(.center).frame(maxWidth: 250)
                }
            } actions: {
                Button("Lancer le test") { model.start() }
                    .buttonStyle(.agrume(.primary, .mini))
                    .keyboardShortcut(.defaultAction)
            }
        }
    }

    private var current: Double { model.phase == .upload ? model.liveUp : model.liveDown }

    private var phaseTitle: String {
        switch model.phase {
        case .connecting: "Connexion au serveur"
        case .download: "Réception"
        case .upload: "Envoi"
        default: "Connexion"
        }
    }
}

// MARK: - Bilan

private struct CitronDoctor: View {
    @Bindable var model: DoctorModel
    @Environment(SystemMonitor.self) private var monitor

    var body: some View {
        CitronPage(eyebrow: "Bilan") {
            if model.loading && model.lastRun == nil {
                ProgressView().controlSize(.small)
                Text("Examen du Mac…").font(.ui(12)).foregroundStyle(Agrume.inkMuted)
            } else {
                CitronFigure(value: model.issues.isEmpty ? "Tout va bien" : "\(model.issues.count)",
                             caption: model.issues.isEmpty ? "aucun point à vérifier" : (model.issues.count > 1 ? "points à vérifier" : "point à vérifier"),
                             size: model.issues.isEmpty ? 30 : 44)
                    .foregroundStyle(model.issues.isEmpty ? Agrume.leaf : Agrume.ink)
                CitronList(height: model.issues.isEmpty ? 60 : 170) {
                    ForEach(model.issues) { issue in
                        HStack(alignment: .firstTextBaseline, spacing: 8) {
                            Circle().fill(levelColor(issue.level)).frame(width: 7, height: 7)
                            Text(issue.text).font(.ui(11.5)).fixedSize(horizontal: false, vertical: true)
                            Spacer(minLength: 0)
                        }
                        .padding(.vertical, 5)
                        .contentShape(Rectangle())
                        .onTapGesture {
                            if issue.opensFullDiskAccess { Permissions.openFullDiskAccessSettings() }
                            else if let section = issue.section { Router.shared.section = section }
                        }
                    }
                    if model.issues.isEmpty, let uptime = model.sections.first?.rows.first(where: { $0.label == "Démarré" }) {
                        Text("Démarré \(uptime.value)").font(.ui(11)).foregroundStyle(Agrume.inkMuted)
                    }
                }
            }
        } actions: {
            Button("Relancer") { model.refresh(monitor: monitor) }
                .buttonStyle(.agrume(.secondary, .mini))
                .disabled(model.loading)
        }
        .onAppear { if model.lastRun == nil && !model.loading { model.refresh(monitor: monitor) } }
    }
}
