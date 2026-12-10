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
            if settings.menuBarShowsTemperature, let t = monitor.thermal.cpu {
                Text(Fmt.temperature(t)).monospacedDigit()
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
                Circle().fill(Agrume.juice).frame(width: 10, height: 10)
                Text("Lemon").font(.display(.wordmark)).tracking(-0.5).foregroundStyle(Agrume.ink)
                Spacer()
                Button("Ouvrir") {
                    if settings.windowStyle == .citron {
                        dismiss()
                        CitronWindowController.shared.show()
                    } else {
                        open(.clean)
                    }
                }
                .buttonStyle(.agrume(.secondary, .mini))
            }

            VStack(spacing: 10) {
                gauge("Processeur", monitor.cpu)
                gauge("Mémoire", monitor.memory.usedFraction)
                gauge("Disque", monitor.disk.usedFraction)
                if let b = monitor.battery { gauge(b.isCharging ? "Batterie · en charge" : "Batterie", b.level, warning: !b.isCharging && b.level < 0.2) }
            }

            HStack {
                Text("↓ \(Fmt.rate(monitor.network.downRate))")
                Spacer()
                Text("↑ \(Fmt.rate(monitor.network.upRate))").foregroundStyle(Agrume.inkSoft)
                Spacer()
                Text(monitor.network.kind).foregroundStyle(Agrume.inkMuted)
            }
            .font(.ui(12, .medium))
            .monospacedDigit()
            .foregroundStyle(Agrume.ink)

            if FanController.shared.isSupported || !monitor.thermal.isEmpty {
                FanMenuRow(thermal: monitor.thermal)
            }

            VStack(alignment: .leading, spacing: 0) {
                Text("Ce qui travaille").font(.display(size: 15, weight: 700)).foregroundStyle(Agrume.ink)
                    .padding(.bottom, 4)
                ForEach(monitor.processes.sorted { $0.cpu > $1.cpu }.prefix(4)) { row in
                    HStack(spacing: 8) {
                        if let icon = ProcessSampler.icon(row) { Image(nsImage: icon).resizable().frame(width: 16, height: 16) }
                        else { Image(systemName: "gearshape").frame(width: 16).foregroundStyle(Agrume.inkFaint) }
                        Text(ProcessSampler.displayName(row)).font(.ui(12)).lineLimit(1).foregroundStyle(Agrume.ink)
                        Spacer()
                        Text(String(format: "%.0f %%", row.cpu)).font(.ui(12, .semibold)).monospacedDigit().foregroundStyle(Agrume.ink)
                        if !row.isSystem {
                            Button { _ = ProcessSampler.stop(row, force: false) } label: {
                                Image(systemName: "stop.circle").foregroundStyle(Agrume.amber)
                            }
                            .buttonStyle(.plain)
                            .help("Arrêter")
                        }
                    }
                    .frame(height: 28)
                    .overlay(alignment: .top) { Hairline() }
                }
            }

            Hairline()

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
            if let ejectMessage { Text(ejectMessage).font(.ui(11)).foregroundStyle(Agrume.inkSoft) }

            Hairline()

            HStack(spacing: 8) {
                VStack(alignment: .leading, spacing: 1) {
                    Text(settings.totalCleaned > 0 ? "\(Fmt.bytes(settings.totalCleaned)) déjà pressés" : "Rien pressé pour l'instant")
                        .font(.ui(12, .semibold)).foregroundStyle(Agrume.leaf)
                    Text(settings.lastCleanDate.map { "Dernier nettoyage \(Fmt.relative($0))" } ?? "Prêt pour un premier nettoyage")
                        .font(.ui(11)).foregroundStyle(Agrume.inkMuted)
                }
                Spacer()
                Button("Nettoyer") { open(.clean) }.buttonStyle(.agrume(.primary, .mini))
                Button { NSApp.terminate(nil) } label: { Image(systemName: "power") }
                    .buttonStyle(.agrume(.secondary, .mini))
                    .help("Quitter Lemon")
            }
        }
        .padding(16)
        .frame(width: 330)
        .background(Agrume.paper)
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

    private func gauge(_ title: String, _ value: Double, warning: Bool = false) -> some View {
        VStack(spacing: 5) {
            HStack {
                Text(title).font(.ui(12)).foregroundStyle(Agrume.inkSoft)
                Spacer()
                Text(Fmt.percent(value)).font(.ui(12, .semibold)).monospacedDigit()
                    .foregroundStyle(warning ? Agrume.warnBar : Agrume.ink)
            }
            ThinGauge(value: value, fill: warning ? Agrume.warnBar : Agrume.ink, track: Agrume.restTrack)
        }
    }

    private func tool(_ title: String, _ symbol: String, active: Bool) -> some View {
        VStack(spacing: 4) {
            Image(systemName: symbol).font(.system(size: 15, weight: .semibold))
            Text(title).font(.ui(11, .medium)).lineLimit(1)
        }
        .foregroundStyle(active ? Agrume.ink : Agrume.inkSoft)
        .frame(maxWidth: .infinity)
        .padding(.vertical, 8)
        .background(RoundedRectangle(cornerRadius: Agrume.Radius.field, style: .continuous).fill(active ? Agrume.pulp : Agrume.pulpSoft))
        .overlay(RoundedRectangle(cornerRadius: Agrume.Radius.field, style: .continuous).strokeBorder(active ? Agrume.juice : Agrume.chipLine))
    }
}
