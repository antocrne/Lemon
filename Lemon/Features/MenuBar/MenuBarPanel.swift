import SwiftUI
import AppKit

/// Icône de la barre des menus : une tranche dessinée en gabarit (s'adapte au thème).
enum MenuBarIcon {
    static let image: NSImage = {
        let size = NSSize(width: 16, height: 16)
        let image = NSImage(size: size, flipped: false) { rect in
            let c = NSPoint(x: rect.midX, y: rect.midY)
            let ring = NSBezierPath(ovalIn: rect.insetBy(dx: 1, dy: 1))
            ring.lineWidth = 1.6
            NSColor.black.setStroke()
            ring.stroke()
            let spokes = NSBezierPath()
            for i in 0..<6 {
                let a = CGFloat(i) * .pi / 3 + .pi / 2
                spokes.move(to: NSPoint(x: c.x + 1.2 * cos(a), y: c.y + 1.2 * sin(a)))
                spokes.line(to: NSPoint(x: c.x + 5.4 * cos(a), y: c.y + 5.4 * sin(a)))
            }
            spokes.lineWidth = 1.3
            spokes.lineCapStyle = .round
            spokes.stroke()
            return true
        }
        image.isTemplate = true
        return image
    }()
}

struct MenuBarLabel: View {
    @Environment(SystemMonitor.self) private var monitor
    @Environment(LemonSettings.self) private var settings

    var body: some View {
        HStack(spacing: 3) {
            Image(nsImage: MenuBarIcon.image)
            if settings.menuBarShowsCPU {
                Text("\(Int((monitor.cpu * 100).rounded())) %").monospacedDigit()
            }
        }
    }
}

struct MenuBarPanel: View {
    @Environment(SystemMonitor.self) private var monitor
    @Environment(LemonSettings.self) private var settings
    @Environment(Router.self) private var router
    @Environment(\.openWindow) private var openWindow
    @Environment(\.dismiss) private var dismiss
    @State private var awake = KeepAwake.shared
    @State private var ejectMessage: String?
    @State private var volumes: [URL] = []

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 8) {
                Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 24, height: 24)
                Text("Lemon").font(.rounded(15, .bold)).foregroundStyle(Citrus.ink)
                Spacer()
                Button("Ouvrir") { open(.clean) }.buttonStyle(.zest(.secondary, compact: true))
            }

            HStack(spacing: 0) {
                gauge("CPU", monitor.cpu, Citrus.zest)
                gauge("Mémoire", monitor.memory.usedFraction, Citrus.fingerLime)
                gauge("Disque", monitor.disk.usedFraction, Citrus.bergamot)
                if let b = monitor.battery { gauge(b.isCharging ? "Charge" : "Batterie", b.level, Citrus.lime) }
            }

            HStack {
                Label(Fmt.rate(monitor.network.downRate), systemImage: "arrow.down").foregroundStyle(Citrus.sky.deep)
                Spacer()
                Label(Fmt.rate(monitor.network.upRate), systemImage: "arrow.up").foregroundStyle(Citrus.orange.deep)
                Spacer()
                Text(monitor.network.kind).foregroundStyle(Citrus.inkFaint)
            }
            .font(.rounded(11.5, .medium))
            .monospacedDigit()

            VStack(alignment: .leading, spacing: 6) {
                SectionLabel(text: "Processus les plus gourmands")
                ForEach(monitor.processes.sorted { $0.cpu > $1.cpu }.prefix(4)) { row in
                    HStack(spacing: 8) {
                        if let icon = ProcessSampler.icon(row) { Image(nsImage: icon).resizable().frame(width: 16, height: 16) }
                        else { Image(systemName: "gearshape").frame(width: 16).foregroundStyle(Citrus.inkFaint) }
                        Text(ProcessSampler.displayName(row)).font(.rounded(12)).lineLimit(1)
                        Spacer()
                        Text(String(format: "%.0f %%", row.cpu)).font(.rounded(12, .semibold)).monospacedDigit()
                        if !row.isSystem {
                            Button { _ = ProcessSampler.stop(row, force: false) } label: {
                                Image(systemName: "stop.circle").foregroundStyle(Citrus.orange)
                            }
                            .buttonStyle(.plain)
                            .help("Arrêter")
                        }
                    }
                }
            }

            Divider().overlay(Citrus.line)

            HStack(spacing: 8) {
                Menu {
                    if awake.isActive { Button("Désactiver") { awake.stop() }; Divider() }
                    Button("15 minutes") { awake.start(minutes: 15) }
                    Button("1 heure") { awake.start(minutes: 60) }
                    Button("3 heures") { awake.start(minutes: 180) }
                    Button("Jusqu'à l'arrêt") { awake.start(minutes: nil) }
                } label: {
                    tool(awake.isActive ? (awake.endDate.map { "Éveil · \(Fmt.duration($0.timeIntervalSinceNow))" } ?? "Éveil · ∞") : "Éveil",
                         awake.isActive ? "cup.and.saucer.fill" : "cup.and.saucer", active: awake.isActive)
                }
                .menuStyle(.button)
                .buttonStyle(.plain)
                .menuIndicator(.hidden)

                Button {
                    dismiss()
                    CleanScreenController.shared.start(seconds: settings.cleanScreenSeconds)
                } label: {
                    tool("Essuyer", "sparkles.rectangle.stack", active: false)
                }
                .buttonStyle(.plain)
                .help("Écran noir pour nettoyer l'écran")

                Button {
                    Task {
                        let failed = await Ejector.ejectAll()
                        ejectMessage = volumes.isEmpty ? "Aucun disque à éjecter" : (failed.isEmpty ? "Disques éjectés" : "Échec : \(failed.joined(separator: ", "))")
                        volumes = Ejector.externalVolumes()
                    }
                } label: {
                    tool(volumes.isEmpty ? "Éjecter" : "Éjecter (\(volumes.count))", "eject", active: false)
                }
                .buttonStyle(.plain)
                .disabled(volumes.isEmpty)
            }
            if let ejectMessage { Text(ejectMessage).font(.rounded(11)).foregroundStyle(Citrus.inkSoft) }

            Divider().overlay(Citrus.line)

            HStack {
                VStack(alignment: .leading, spacing: 1) {
                    Text(settings.totalCleaned > 0 ? "\(Fmt.bytes(settings.totalCleaned)) pressés" : "Rien pressé pour l'instant")
                        .font(.rounded(11.5, .semibold)).foregroundStyle(Citrus.leafDeep)
                    Text(settings.lastCleanDate.map { "Dernier nettoyage \(Fmt.relative($0))" } ?? "Prêt pour un premier nettoyage")
                        .font(.rounded(10.5)).foregroundStyle(Citrus.inkFaint)
                }
                Spacer()
                Button("Nettoyer") { open(.clean) }.buttonStyle(.zest(.primary, compact: true))
                Button { NSApp.terminate(nil) } label: { Image(systemName: "power") }
                    .buttonStyle(.zest(.quiet, compact: true))
                    .help("Quitter Lemon")
            }
        }
        .padding(16)
        .frame(width: 330)
        .background(Citrus.canvas)
        .onAppear {
            monitor.requestProcesses(true)
            volumes = Ejector.externalVolumes()
        }
        .onDisappear { monitor.requestProcesses(false) }
    }

    private func open(_ section: AppSection) {
        dismiss()
        router.section = section
        openWindow(id: "main")
        NSApp.activate(ignoringOtherApps: true)
    }

    private func gauge(_ title: String, _ value: Double, _ color: Color) -> some View {
        VStack(spacing: 5) {
            MiniSlice(value: value, tint: color, size: 44)
            Text(Fmt.percent(value)).font(.rounded(12, .bold)).monospacedDigit().foregroundStyle(Citrus.ink)
            Text(title).font(.rounded(10.5)).foregroundStyle(Citrus.inkSoft)
        }
        .frame(maxWidth: .infinity)
    }

    private func tool(_ title: String, _ symbol: String, active: Bool) -> some View {
        VStack(spacing: 4) {
            Image(systemName: symbol).font(.system(size: 15, weight: .semibold))
            Text(title).font(.rounded(10.5, .medium)).lineLimit(1)
        }
        .foregroundStyle(active ? Citrus.onLemon : Citrus.ink)
        .frame(maxWidth: .infinity)
        .padding(.vertical, 8)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(active ? Citrus.lemon : Citrus.card))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Citrus.line))
    }
}
