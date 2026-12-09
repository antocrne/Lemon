import SwiftUI

/// Moniteur — maquette « C · Moniteur ».
struct StatusView: View {
    @Environment(SystemMonitor.self) private var monitor

    var body: some View {
        AgrumeScreen {
            ScreenHeader(eyebrow: "Moniteur · \(monitor.machine.chip) · \(Fmt.memory(monitor.machine.memory)) · \(monitor.machine.osVersion)",
                         title: headline, subtitle: subline)

            Grid(horizontalSpacing: 16) {
                GridRow {
                    StatCard(title: "Processeur", value: Fmt.percent(monitor.cpu), fraction: monitor.cpu,
                             note: "Utilisateur \(Fmt.percent(monitor.cpuUser)) · Système \(Fmt.percent(monitor.cpuSystem))")
                    StatCard(title: "Mémoire", value: Fmt.percent(monitor.memory.usedFraction), fraction: monitor.memory.usedFraction,
                             note: "\(Fmt.memory(monitor.memory.used)) sur \(Fmt.memory(monitor.memory.total)) · \(monitor.memory.pressureLabel.lowercased())",
                             warning: monitor.memory.pressureLevel >= 4)
                    StatCard(title: "Disque", value: Fmt.percent(monitor.disk.usedFraction), fraction: monitor.disk.usedFraction,
                             note: "\(Fmt.bytes(monitor.disk.available)) disponibles",
                             warning: monitor.disk.usedFraction > 0.9)
                    if let b = monitor.battery {
                        StatCard(title: "Batterie", value: Fmt.percent(b.level), fraction: b.level,
                                 note: batteryNote(b), warning: batteryIsLow)
                    } else if let gpu = monitor.gpu {
                        StatCard(title: "Graphismes", value: Fmt.percent(gpu), fraction: gpu, note: monitor.machine.chip)
                    }
                }
            }
            .padding(.top, 30)

            HStack(alignment: .top, spacing: 40) {
                ProcessPanel().frame(maxWidth: .infinity, alignment: .topLeading)
                VStack(alignment: .leading, spacing: 0) {
                    SectionTitle("Réseau et graphismes")
                        .frame(minHeight: 32)
                    KeyValueRow(label: monitor.network.kind, value: monitor.network.localIP, height: 36, fontSize: 14, divider: true)
                    KeyValueRow(label: "Réception", value: Fmt.rate(monitor.network.downRate), height: 36, fontSize: 14, divider: true)
                    KeyValueRow(label: "Envoi", value: Fmt.rate(monitor.network.upRate), height: 36, fontSize: 14, divider: true)
                    if let gpu = monitor.gpu {
                        KeyValueRow(label: "Graphismes", value: Fmt.percent(gpu), height: 36, fontSize: 14, divider: true)
                    }
                    KeyValueRow(label: "Charge moyenne", value: monitor.load.map { String(format: "%.1f", $0) }.joined(separator: " · "),
                                height: 36, fontSize: 14, divider: true)
                    if !monitor.thermal.isEmpty {
                        ThermalPanel(thermal: monitor.thermal, batteryFallback: monitor.battery?.temperature)
                            .padding(.top, 28)
                    }
                    if FanController.shared.isSupported {
                        FanPanel().padding(.top, 28)
                    }
                }
                .frame(width: 260)
            }
            .padding(.top, 30)
        }
        .onAppear { monitor.requestProcesses(true) }
        .onDisappear { monitor.requestProcesses(false) }
    }

    private var batteryIsLow: Bool {
        guard let b = monitor.battery else { return false }
        return b.level < 0.2 && !b.isCharging && !b.onAC
    }

    private var headline: String {
        let pressure = monitor.memory.pressureLevel
        if let t = monitor.thermal.cpu, t >= ThermalLevel.hot { return "Le Mac chauffe." }
        if monitor.cpu > 0.85 || pressure >= 4 { return "Le Mac force." }
        if monitor.cpu > 0.6 || pressure >= 2 { return "Le Mac travaille." }
        return "Le Mac respire."
    }

    private var subline: String {
        var text = "Processeur à \(Fmt.percent(monitor.cpu))"
        if let t = monitor.thermal.cpu { text += " et \(Fmt.temperature(t))" }
        text += ", pression mémoire \(monitor.memory.pressureLabel.lowercased())."
        if batteryIsLow, let b = monitor.battery {
            text += " Pensez à brancher : batterie à \(Fmt.percent(b.level))."
        }
        return text
    }

    private func batteryNote(_ b: BatterySnapshot) -> String {
        var parts: [String] = []
        if b.isCharging { parts.append("En charge") }
        else if b.onAC { parts.append("Sur secteur") }
        else if let min = b.minutesRemaining { parts.append(Fmt.duration(TimeInterval(min * 60))) }
        if let h = b.health { parts.append("santé \(Fmt.percent(h))") }
        return parts.isEmpty ? "Sur batterie" : parts.joined(separator: " · ")
    }
}

/// Teinte de charge (barre des menus) : encre, puis ambre, puis alerte.
func loadTint(_ value: Double) -> Color {
    value > 0.85 ? Agrume.danger : (value > 0.6 ? Agrume.amber : Agrume.ink)
}

// MARK: - Processus

struct ProcessPanel: View {
    @Environment(SystemMonitor.self) private var monitor
    @State private var expanded = false
    @State private var sortByMemory = false
    @State private var search = ""
    @State private var explaining: ProcessRow?
    @State private var pendingStop: (row: ProcessRow, force: Bool)?
    @State private var message: String?
    /// Ordre figé pendant le survol, pour que les lignes ne bougent pas sous le curseur.
    @State private var frozenOrder: [Int32]?

    private var rows: [ProcessRow] {
        let filtered = search.isEmpty ? monitor.processes
            : monitor.processes.filter { $0.name.localizedCaseInsensitiveContains(search) || "\($0.pid)" == search }
        if let frozenOrder {
            let byPID = Dictionary(filtered.map { ($0.pid, $0) }, uniquingKeysWith: { a, _ in a })
            return frozenOrder.compactMap { byPID[$0] }
        }
        return Array(filtered.sorted { sortByMemory ? $0.memory > $1.memory : $0.cpu > $1.cpu }.prefix(expanded ? 25 : 4))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            SectionTitle(text: "Ce qui travaille") {
                if let message {
                    Text(message).font(.ui(12)).foregroundStyle(Agrume.inkMuted).transition(.opacity)
                }
                Button(expanded ? "Réduire" : "Tous les processus") {
                    withAnimation(.easeOut(duration: 0.2)) { expanded.toggle(); frozenOrder = nil }
                }
                .buttonStyle(.agrume(.link))
            }
            .frame(minHeight: 32)

            if expanded {
                HStack(spacing: 12) {
                    TextField("Rechercher", text: $search)
                        .textFieldStyle(.roundedBorder)
                        .frame(maxWidth: 220)
                    Picker("Trier par", selection: $sortByMemory) {
                        Text("Processeur").tag(false)
                        Text("Mémoire").tag(true)
                    }
                    .pickerStyle(.segmented)
                    .frame(width: 200)
                    .labelsHidden()
                    .onChange(of: sortByMemory) { _, _ in frozenOrder = nil }
                }
                .padding(.vertical, 10)
            }

            if monitor.processes.isEmpty {
                ProgressView().controlSize(.small).padding(.vertical, 20)
            }
            LazyVStack(spacing: 0) {
                ForEach(rows) { row in
                    ProcessLine(row: row, detailed: expanded,
                                onExplain: { explaining = row },
                                onStop: { force in pendingStop = (row, force) })
                }
            }
            .onHover { inside in frozenOrder = inside ? rows.map(\.pid) : nil }
        }
        .sheet(item: $explaining) { row in
            ProcessExplanationSheet(row: row, all: monitor.processes)
        }
        .confirmationDialog(pendingStop.map { $0.force ? "Forcer à quitter \(ProcessSampler.displayName($0.row)) ?" : "Arrêter \(ProcessSampler.displayName($0.row)) ?" } ?? "",
                            isPresented: Binding(get: { pendingStop != nil }, set: { if !$0 { pendingStop = nil } }),
                            titleVisibility: .visible) {
            Button(pendingStop?.force == true ? "Forcer à quitter" : "Arrêter", role: .destructive) {
                guard let p = pendingStop else { return }
                let error = ProcessSampler.stop(p.row, force: p.force)
                flash(error?.localizedDescription ?? "\(ProcessSampler.displayName(p.row)) arrêté")
                pendingStop = nil
            }
        } message: {
            Text(pendingStop?.force == true
                 ? "Le processus s'arrête immédiatement : les données non enregistrées peuvent être perdues."
                 : "Lemon va demander au processus de se fermer. Le travail non enregistré peut être perdu.")
        }
    }

    private func flash(_ text: String) {
        withAnimation { message = text }
        Task { try? await Task.sleep(for: .seconds(3)); withAnimation { message = nil } }
    }
}

private struct ProcessLine: View {
    let row: ProcessRow
    let detailed: Bool
    let onExplain: () -> Void
    let onStop: (Bool) -> Void
    @State private var hovering = false

    var body: some View {
        HStack(spacing: 12) {
            if detailed {
                Group {
                    if let icon = ProcessSampler.icon(row) {
                        Image(nsImage: icon).resizable()
                    } else {
                        Image(systemName: row.isSystem ? "gearshape" : "terminal").foregroundStyle(Agrume.inkFaint)
                    }
                }
                .frame(width: 18, height: 18)
            }
            Text(ProcessSampler.displayName(row)).font(.ui(14)).foregroundStyle(Agrume.ink).lineLimit(1)
            if detailed {
                Text("PID \(row.pid)").font(.ui(12)).foregroundStyle(Agrume.inkMuted)
            }
            Spacer()
            // Les boutons restent dans la mise en page (seulement masqués) pour ne pas disparaître pendant le clic.
            HStack(spacing: 10) {
                Button("Pourquoi ?", action: onExplain)
                if !row.isSystem {
                    Button("Arrêter") { onStop(false) }
                }
            }
            .buttonStyle(.agrume(.link))
            .font(.ui(12))
            .opacity(hovering ? 1 : 0)
            Text(String(format: "%.1f %%", row.cpu).replacingOccurrences(of: ".", with: ","))
                .font(.ui(14, .semibold)).monospacedDigit()
                .foregroundStyle(row.cpu > 50 ? Agrume.amber : Agrume.ink)
                .frame(width: 64, alignment: .trailing)
            if detailed {
                Text(Fmt.memory(row.memory)).font(.ui(13)).monospacedDigit().foregroundStyle(Agrume.inkSoft)
                    .frame(width: 80, alignment: .trailing)
            }
        }
        .frame(height: 36)
        .overlay(alignment: .bottom) { Hairline() }
        .contentShape(Rectangle())
        .onHover { hovering = $0 }
        .contextMenu {
            Button("Pourquoi ce processus tourne-t-il ?", action: onExplain)
            Button("Copier le PID") { FileRemover.copyPath("\(row.pid)") }
            Button("Copier le nom") { FileRemover.copyPath(row.name) }
            if row.command.hasPrefix("/") { Button("Révéler dans le Finder") { FileRemover.reveal(row.command) } }
            Divider()
            Button("Arrêter") { onStop(false) }
            Button("Forcer à quitter") { onStop(true) }
        }
    }
}

private struct ProcessExplanationSheet: View {
    let row: ProcessRow
    let all: [ProcessRow]
    @Environment(\.dismiss) private var dismiss
    @State private var info: ProcessExplanation?

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 12) {
                if let icon = ProcessSampler.icon(row) { Image(nsImage: icon).resizable().frame(width: 36, height: 36) }
                VStack(alignment: .leading, spacing: 4) {
                    Text("Pourquoi \(ProcessSampler.displayName(row)) tourne ?").displayStyle(.section)
                    Text("PID \(row.pid) · \(row.user) · \(String(format: "%.1f", row.cpu)) % CPU · \(Fmt.memory(row.memory))")
                        .font(.ui(12)).foregroundStyle(Agrume.inkMuted)
                }
            }
            if let info {
                Text(info.summary).font(.ui(14)).foregroundStyle(Agrume.ink)
                if !info.warnings.isEmpty {
                    VStack(alignment: .leading, spacing: 6) {
                        ForEach(info.warnings, id: \.self) { w in
                            Label(w, systemImage: "exclamationmark.triangle").font(.ui(13)).foregroundStyle(Agrume.amberInk)
                        }
                    }
                }
                VStack(alignment: .leading, spacing: 8) {
                    detail("Chaîne", info.chain.joined(separator: "  ←  "))
                    detail("Exécutable", info.executable)
                    if let s = info.started { detail("Démarré", s) }
                    if let l = info.launchdLabel { detail("Service launchd", l) }
                    if !info.ports.isEmpty { detail("Ports en écoute", info.ports.joined(separator: ", ")) }
                    if let w = info.workingDirectory { detail("Dossier de travail", w) }
                    if let f = info.openFiles { detail("Fichiers ouverts", "\(f)") }
                }
                .padding(14)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(RoundedRectangle(cornerRadius: Agrume.Radius.callout, style: .continuous).fill(Agrume.pulpSoft))
            } else {
                HStack { ProgressView().controlSize(.small); Text("Enquête en cours…").font(.ui(13)).foregroundStyle(Agrume.inkSoft) }
            }
            HStack(spacing: 10) {
                Button("Copier le résumé") { if let info { FileRemover.copyPath(info.asText) } }
                    .buttonStyle(.agrume(.secondary, .small))
                if row.command.hasPrefix("/") {
                    Button("Révéler") { FileRemover.reveal(row.command) }.buttonStyle(.agrume(.secondary, .small))
                }
                Spacer()
                Button("Fermer") { dismiss() }.buttonStyle(.agrume(.primary, .small)).keyboardShortcut(.defaultAction)
            }
        }
        .padding(24)
        .frame(width: 560)
        .background(Agrume.paper)
        .task { info = await ProcessExplanation.build(for: row, all: all) }
    }

    private func detail(_ label: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label).font(.ui(12, .semibold)).foregroundStyle(Agrume.inkMuted)
            Text(value).font(.system(size: 12, design: .monospaced)).foregroundStyle(Agrume.ink).textSelection(.enabled)
        }
    }
}
