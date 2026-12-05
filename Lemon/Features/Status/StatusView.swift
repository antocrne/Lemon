import SwiftUI

struct StatusView: View {
    @Environment(SystemMonitor.self) private var monitor
    private let columns = [GridItem(.adaptive(minimum: 300), spacing: 16)]

    var body: some View {
        ScreenScroll {
            header
            LazyVGrid(columns: columns, spacing: 16) {
                CPUTile()
                MemoryTile()
                DiskTile()
                NetworkTile()
                if monitor.battery != nil { BatteryTile() }
                if monitor.gpu != nil { GPUTile() }
            }
            ProcessPanel()
        }
        .onAppear { monitor.requestProcesses(true) }
        .onDisappear { monitor.requestProcesses(false) }
    }

    private var header: some View {
        HeroPanel {
            HStack(spacing: 24) {
                SliceGauge(progress: monitor.cpu, tint: loadTint(monitor.cpu))
                    .frame(width: 110, height: 110)
                VStack(alignment: .leading, spacing: 6) {
                    Text("MONITEUR").font(.rounded(12, .bold)).tracking(1).foregroundStyle(Citrus.leafDeep)
                    Text(monitor.machine.hostName).font(.rounded(26, .bold)).foregroundStyle(Citrus.ink)
                    Text("\(monitor.machine.chip) · \(Fmt.memory(monitor.machine.memory)) · \(monitor.machine.osVersion)")
                        .font(.rounded(13)).foregroundStyle(Citrus.inkSoft)
                    HStack(spacing: 8) {
                        Pill(text: "Allumé depuis \(Fmt.duration(monitor.uptime))", tint: Citrus.leaf, symbol: "power")
                        Pill(text: "Charge \(monitor.load.map { String(format: "%.1f", $0) }.joined(separator: " · "))",
                             tint: Citrus.bergamot, symbol: "gauge.with.dots.needle.33percent")
                    }
                    .padding(.top, 4)
                }
                Spacer()
            }
        }
    }
}

func loadTint(_ value: Double) -> Color {
    value > 0.85 ? Citrus.bloodOrange : (value > 0.6 ? Citrus.orange : Citrus.leaf)
}

// MARK: - Tuiles

private struct Tile<Content: View>: View {
    let title: String
    let symbol: String
    let tint: Color
    var value: String
    @ViewBuilder var content: Content

    var body: some View {
        Card(padding: 16) {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 10) {
                    IconChip(symbol: symbol, tint: tint, size: 28)
                    Text(title).font(.rounded(13, .semibold)).foregroundStyle(Citrus.inkSoft)
                    Spacer()
                    Text(value).font(.rounded(20, .bold)).monospacedDigit().foregroundStyle(Citrus.ink)
                        .contentTransition(.numericText())
                }
                content
            }
        }
        .frame(minHeight: 190, alignment: .top)
    }
}

private struct StatLine: View {
    let label: String
    let value: String
    var body: some View {
        HStack {
            Text(label).font(.rounded(12)).foregroundStyle(Citrus.inkSoft)
            Spacer()
            Text(value).font(.rounded(12, .semibold)).monospacedDigit().foregroundStyle(Citrus.ink)
        }
    }
}

private struct CPUTile: View {
    @Environment(SystemMonitor.self) private var m
    var body: some View {
        Tile(title: "Processeur", symbol: "cpu", tint: Citrus.zest, value: Fmt.percent(m.cpu)) {
            Sparkline(values: m.cpuHistory, maxValue: 1, tint: Citrus.zest).frame(height: 46)
            HStack(alignment: .bottom, spacing: 3) {
                ForEach(Array(m.perCore.enumerated()), id: \.offset) { _, v in
                    VStack {
                        Spacer(minLength: 0)
                        RoundedRectangle(cornerRadius: 2).fill(loadTint(v)).frame(height: max(2, 30 * v))
                    }
                    .frame(maxWidth: .infinity)
                    .background(RoundedRectangle(cornerRadius: 2).fill(Citrus.cardAlt))
                }
            }
            .frame(height: 30)
            .animation(.easeOut(duration: 0.4), value: m.perCore)
            StatLine(label: "Utilisateur · Système", value: "\(Fmt.percent(m.cpuUser)) · \(Fmt.percent(m.cpuSystem))")
        }
    }
}

private struct MemoryTile: View {
    @Environment(SystemMonitor.self) private var m
    var body: some View {
        let mem = m.memory
        Tile(title: "Mémoire", symbol: "memorychip", tint: Citrus.fingerLime, value: Fmt.percent(mem.usedFraction)) {
            GeometryReader { geo in
                HStack(spacing: 2) {
                    segment(mem.app, mem.total, Citrus.fingerLime, geo.size.width)
                    segment(mem.wired, mem.total, Citrus.orange, geo.size.width)
                    segment(mem.compressed, mem.total, Citrus.grapefruit, geo.size.width)
                    Spacer(minLength: 0)
                }
                .background(Capsule().fill(Citrus.cardAlt))
                .clipShape(Capsule())
            }
            .frame(height: 10)
            HStack(spacing: 12) {
                legend("Apps", Citrus.fingerLime)
                legend("Câblée", Citrus.orange)
                legend("Compressée", Citrus.grapefruit)
            }
            StatLine(label: "Utilisée", value: "\(Fmt.memory(mem.used)) sur \(Fmt.memory(mem.total))")
            StatLine(label: "Swap", value: mem.swapTotal > 0 ? "\(Fmt.memory(mem.swapUsed)) / \(Fmt.memory(mem.swapTotal))" : "Aucun")
            HStack {
                Text("Pression").font(.rounded(12)).foregroundStyle(Citrus.inkSoft)
                Spacer()
                Pill(text: mem.pressureLabel, tint: mem.pressureLevel >= 4 ? Citrus.bloodOrange : (mem.pressureLevel >= 2 ? Citrus.orange : Citrus.leaf))
            }
        }
    }

    private func segment(_ v: Int64, _ total: Int64, _ c: Color, _ width: CGFloat) -> some View {
        Rectangle().fill(c).frame(width: total > 0 ? width * CGFloat(Double(v) / Double(total)) : 0)
    }

    private func legend(_ t: String, _ c: Color) -> some View {
        HStack(spacing: 4) {
            Circle().fill(c).frame(width: 7, height: 7)
            Text(t).font(.rounded(11)).foregroundStyle(Citrus.inkSoft)
        }
    }
}

private struct DiskTile: View {
    @Environment(SystemMonitor.self) private var m
    var body: some View {
        Tile(title: m.disk.name, symbol: "internaldrive", tint: Citrus.bergamot, value: Fmt.percent(m.disk.usedFraction)) {
            HStack(spacing: 16) {
                MiniSlice(value: m.disk.usedFraction, tint: loadTint(m.disk.usedFraction), size: 70)
                VStack(spacing: 8) {
                    StatLine(label: "Utilisé", value: Fmt.bytes(m.disk.used))
                    StatLine(label: "Disponible", value: Fmt.bytes(m.disk.available))
                    StatLine(label: "Capacité", value: Fmt.bytes(m.disk.total))
                }
            }
        }
    }
}

private struct NetworkTile: View {
    @Environment(SystemMonitor.self) private var m
    var body: some View {
        let peak = max((m.downHistory + m.upHistory).max() ?? 1, 1024)
        Tile(title: "Réseau · \(m.network.kind)", symbol: "network", tint: Citrus.sky, value: m.network.localIP) {
            ZStack {
                Sparkline(values: m.downHistory, maxValue: peak, tint: Citrus.sky)
                Sparkline(values: m.upHistory, maxValue: peak, tint: Citrus.orange)
            }
            .frame(height: 50)
            StatLine(label: "↓ Réception", value: Fmt.rate(m.network.downRate))
            StatLine(label: "↑ Envoi", value: Fmt.rate(m.network.upRate))
        }
    }
}

private struct BatteryTile: View {
    @Environment(SystemMonitor.self) private var m
    var body: some View {
        if let b = m.battery {
            Tile(title: "Batterie", symbol: b.isCharging ? "battery.100.bolt" : "battery.75", tint: Citrus.lime,
                 value: Fmt.percent(b.level)) {
                JuiceBar(value: b.level, tint: b.level < 0.2 ? Citrus.bloodOrange : Citrus.lime, height: 10)
                StatLine(label: "État", value: b.isCharging ? "En charge" : (b.onAC ? "Sur secteur" : "Sur batterie"))
                if let min = b.minutesRemaining {
                    StatLine(label: b.isCharging ? "Charge complète dans" : "Autonomie", value: Fmt.duration(TimeInterval(min * 60)))
                }
                if let h = b.health { StatLine(label: "Santé", value: Fmt.percent(h)) }
                if let c = b.cycleCount { StatLine(label: "Cycles", value: "\(c)") }
                if let t = b.temperature { StatLine(label: "Température", value: String(format: "%.1f °C", t)) }
            }
        }
    }
}

private struct GPUTile: View {
    @Environment(SystemMonitor.self) private var m
    var body: some View {
        Tile(title: "Graphismes", symbol: "square.3.layers.3d", tint: Citrus.grapefruit, value: Fmt.percent(m.gpu ?? 0)) {
            Sparkline(values: m.gpuHistory, maxValue: 1, tint: Citrus.grapefruit).frame(height: 60)
            StatLine(label: "Puce", value: m.machine.chip)
        }
    }
}

// MARK: - Processus

struct ProcessPanel: View {
    @Environment(SystemMonitor.self) private var monitor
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
        return Array(filtered.sorted { sortByMemory ? $0.memory > $1.memory : $0.cpu > $1.cpu }.prefix(25))
    }

    var body: some View {
        Card(padding: 0) {
            VStack(spacing: 0) {
                HStack(spacing: 12) {
                    Text("Processus").font(.rounded(16, .bold)).foregroundStyle(Citrus.ink)
                    if let message {
                        Text(message).font(.rounded(12)).foregroundStyle(Citrus.inkSoft).transition(.opacity)
                    }
                    Spacer()
                    TextField("Rechercher", text: $search)
                        .textFieldStyle(.roundedBorder)
                        .frame(width: 180)
                    Picker("", selection: $sortByMemory) {
                        Text("CPU").tag(false)
                        Text("Mémoire").tag(true)
                    }
                    .pickerStyle(.segmented)
                    .frame(width: 160)
                    .labelsHidden()
                    .onChange(of: sortByMemory) { _, _ in frozenOrder = nil }
                }
                .padding(16)
                Divider().overlay(Citrus.line)
                if monitor.processes.isEmpty {
                    ProgressView().padding(30)
                }
                LazyVStack(spacing: 0) {
                    ForEach(rows) { row in
                        ProcessLine(row: row,
                                    onExplain: { explaining = row },
                                    onStop: { force in pendingStop = (row, force) })
                        Divider().overlay(Citrus.line).padding(.leading, 52)
                    }
                }
                .onHover { inside in frozenOrder = inside ? rows.map(\.pid) : nil }
            }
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
    let onExplain: () -> Void
    let onStop: (Bool) -> Void
    @State private var hovering = false

    var body: some View {
        HStack(spacing: 12) {
            Group {
                if let icon = ProcessSampler.icon(row) {
                    Image(nsImage: icon).resizable()
                } else {
                    Image(systemName: row.isSystem ? "gearshape" : "terminal")
                        .foregroundStyle(Citrus.inkFaint)
                }
            }
            .frame(width: 22, height: 22)
            VStack(alignment: .leading, spacing: 1) {
                Text(ProcessSampler.displayName(row)).font(.rounded(13, .medium)).foregroundStyle(Citrus.ink).lineLimit(1)
                Text("PID \(row.pid) · \(row.user)").font(.rounded(11)).foregroundStyle(Citrus.inkFaint)
            }
            Spacer()
            // Les boutons restent dans la mise en page (seulement masqués) pour ne pas disparaître pendant le clic.
            HStack(spacing: 6) {
                RoundIconButton(symbol: "questionmark", help: "Pourquoi ce processus tourne-t-il ?", action: onExplain)
                if !row.isSystem {
                    RoundIconButton(symbol: "stop.fill", help: "Arrêter", tint: Citrus.orange) { onStop(false) }
                    RoundIconButton(symbol: "xmark.octagon.fill", help: "Forcer à quitter", tint: Citrus.bloodOrange) { onStop(true) }
                }
            }
            .opacity(hovering ? 1 : 0)
            Text(String(format: "%.1f %%", row.cpu)).font(.rounded(12.5, .semibold)).monospacedDigit()
                .foregroundStyle(row.cpu > 50 ? Citrus.bloodOrange : Citrus.ink)
                .frame(width: 64, alignment: .trailing)
            Text(Fmt.memory(row.memory)).font(.rounded(12.5)).monospacedDigit().foregroundStyle(Citrus.inkSoft)
                .frame(width: 80, alignment: .trailing)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
        .background(hovering ? Citrus.cardAlt.opacity(0.6) : .clear)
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
                else { IconChip(symbol: "questionmark.circle", tint: Citrus.zest, size: 36) }
                VStack(alignment: .leading) {
                    Text("Pourquoi \(ProcessSampler.displayName(row)) tourne ?").font(.rounded(18, .bold))
                    Text("PID \(row.pid) · \(row.user) · \(String(format: "%.1f", row.cpu)) % CPU · \(Fmt.memory(row.memory))")
                        .font(.rounded(12)).foregroundStyle(Citrus.inkSoft)
                }
            }
            if let info {
                Text(info.summary).font(.rounded(14)).foregroundStyle(Citrus.ink)
                if !info.warnings.isEmpty {
                    VStack(alignment: .leading, spacing: 6) {
                        ForEach(info.warnings, id: \.self) { w in
                            Label(w, systemImage: "exclamationmark.triangle.fill").font(.rounded(12.5)).foregroundStyle(Citrus.bloodOrange.deep)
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
                .background(RoundedRectangle(cornerRadius: 14).fill(Citrus.cardAlt))
            } else {
                HStack { ProgressView().controlSize(.small); Text("Enquête en cours…").foregroundStyle(Citrus.inkSoft) }
            }
            HStack {
                Button("Copier le résumé") { if let info { FileRemover.copyPath(info.asText) } }.buttonStyle(.peel)
                if row.command.hasPrefix("/") {
                    Button("Révéler") { FileRemover.reveal(row.command) }.buttonStyle(.peel)
                }
                Spacer()
                Button("Fermer") { dismiss() }.buttonStyle(.zest).keyboardShortcut(.defaultAction)
            }
        }
        .padding(24)
        .frame(width: 560)
        .background(Citrus.canvas)
        .task { info = await ProcessExplanation.build(for: row, all: all) }
    }

    private func detail(_ label: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label.uppercased()).font(.rounded(10, .bold)).tracking(0.6).foregroundStyle(Citrus.inkFaint)
            Text(value).font(.system(size: 12, design: .monospaced)).foregroundStyle(Citrus.ink).textSelection(.enabled)
        }
    }
}
