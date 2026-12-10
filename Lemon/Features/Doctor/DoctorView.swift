import SwiftUI
import Observation

struct DoctorRow: Identifiable {
    enum Level { case ok, warn, bad, info }
    let id = UUID()
    let label: String
    let value: String
    var level: Level = .info
}

struct DoctorIssue: Identifiable {
    let id = UUID()
    let text: String
    let level: DoctorRow.Level
    var section: AppSection?
    var opensFullDiskAccess = false
}

@Observable @MainActor
final class DoctorModel {
    var issues: [DoctorIssue] = []
    var sections: [(title: String, rows: [DoctorRow])] = []
    var loading = false
    var copied = false
    var lastRun: Date?

    func refresh(monitor: SystemMonitor) {
        loading = true
        Task {
            async let sip = Shell.run("/usr/bin/csrutil", ["status"])
            async let fv = Shell.run("/usr/bin/fdesetup", ["status"])
            async let gk = Shell.run("/usr/sbin/spctl", ["--status"])
            async let fw = Shell.run("/usr/libexec/ApplicationFirewall/socketfilterfw", ["--getglobalstate"])
            async let trash = Task.detached { DiskUsage.allocatedSize(homePath + "/.Trash") }.value
            let (sipR, fvR, gkR, fwR, trashSize) = await (sip, fv, gk, fw, trash)

            let fda = Permissions.hasFullDiskAccess
            let m = monitor.machine
            let disk = Probe.disk()
            let mem = Probe.memory()
            let battery = Probe.battery()
            let uptime = Probe.uptime()
            let awake = Probe.awakeTime()
            let boot = Probe.bootDate()
            let settings = LemonSettings.shared

            var issues: [DoctorIssue] = []
            if !fda {
                issues.append(DoctorIssue(text: "L'accès complet au disque n'est pas accordé : certaines analyses et cibles de nettoyage sont ignorées.",
                                          level: .warn, opensFullDiskAccess: true))
            }
            if disk.usedFraction > 0.9 {
                issues.append(DoctorIssue(text: "Le disque de démarrage est rempli à plus de 90 %. Libérez de l'espace pour garder macOS en forme.",
                                          level: .bad, section: .clean))
            }
            if mem.pressureLevel >= 2 {
                issues.append(DoctorIssue(text: "La pression mémoire est élevée. Fermer les apps inutilisées aidera.", level: .warn, section: .status))
            }
            if let h = battery?.health, h < 0.8 {
                issues.append(DoctorIssue(text: "La santé de la batterie est à \(Fmt.percent(h)). Un passage en Apple Store est conseillé.", level: .warn))
            }
            if let c = battery?.cycleCount, c > 1000 {
                issues.append(DoctorIssue(text: "La batterie compte \(c) cycles, au-delà de sa durée de vie typique.", level: .warn))
            }
            if trashSize > 5_000_000_000 {
                issues.append(DoctorIssue(text: "La Corbeille dépasse 5 Go (\(Fmt.bytes(trashSize))). Videz-la depuis Nettoyer.", level: .warn, section: .clean))
            }
            if uptime > 21 * 86_400 {
                issues.append(DoctorIssue(text: "Pas de redémarrage depuis \(Fmt.duration(uptime)). Un redémarrage libère souvent des processus bloqués.", level: .info))
            }
            let sipOn = sipR.out.contains("enabled")
            let fvOn = fvR.out.contains("On")
            let gkOn = gkR.out.contains("enabled")
            let fwOn = fwR.out.contains("enabled") || fwR.out.contains("State = 1") || fwR.out.contains("State = 2")
            if !sipOn { issues.append(DoctorIssue(text: "La protection de l'intégrité du système (SIP) est désactivée.", level: .bad)) }
            if !fvOn { issues.append(DoctorIssue(text: "FileVault est désactivé : le disque n'est pas chiffré.", level: .warn)) }

            self.issues = issues
            self.sections = [
                ("Système", [
                    DoctorRow(label: "Modèle", value: m.model),
                    DoctorRow(label: "Puce", value: m.chip),
                    DoctorRow(label: "Cœurs", value: [m.performanceCores.map { "\($0) performance" }, m.efficiencyCores.map { "\($0) efficacité" }]
                        .compactMap { $0 }.joined(separator: " · ").ifEmpty("\(m.cores)")),
                    DoctorRow(label: "Mémoire", value: Fmt.memory(m.memory)),
                    DoctorRow(label: "Système", value: m.osVersion),
                    DoctorRow(label: "Démarré", value: boot.map { "\(Fmt.bootDate($0)) · il y a \(Fmt.duration(uptime))" } ?? "il y a \(Fmt.duration(uptime))"),
                    DoctorRow(label: "Temps éveillé", value: "\(Fmt.duration(awake)) hors veille"),
                    DoctorRow(label: "Disque", value: "\(Fmt.bytes(disk.available)) libres sur \(Fmt.bytes(disk.total))",
                              level: disk.usedFraction > 0.9 ? .bad : (disk.usedFraction > 0.8 ? .warn : .ok)),
                    DoctorRow(label: "Pression mémoire", value: mem.pressureLabel, level: mem.pressureLevel >= 2 ? .warn : .ok),
                ] + (battery.map { b in [
                    DoctorRow(label: "Batterie", value: [b.health.map { "santé \(Fmt.percent($0))" }, b.cycleCount.map { "\($0) cycles" }]
                        .compactMap { $0 }.joined(separator: " · ").ifEmpty(Fmt.percent(b.level)),
                              level: (b.health ?? 1) < 0.8 ? .warn : .ok),
                ] } ?? [])),
                ("Sécurité", [
                    DoctorRow(label: "Protection de l'intégrité (SIP)", value: sipOn ? "Activée" : "Désactivée", level: sipOn ? .ok : .bad),
                    DoctorRow(label: "FileVault", value: fvOn ? "Activé" : "Désactivé", level: fvOn ? .ok : .warn),
                    DoctorRow(label: "Gatekeeper", value: gkOn ? "Activé" : "Désactivé", level: gkOn ? .ok : .warn),
                    DoctorRow(label: "Coupe-feu", value: fwOn ? "Activé" : "Désactivé", level: fwOn ? .ok : .info),
                ]),
                ("Permissions", [
                    DoctorRow(label: "Accès complet au disque", value: fda ? "Accordé" : "Non accordé", level: fda ? .ok : .warn),
                ]),
                ("Configuration de Lemon", [
                    DoctorRow(label: "Suppression des caches", value: settings.removalMode.title),
                    DoctorRow(label: "Éléments protégés", value: "\(settings.protectedPaths.count)"),
                    DoctorRow(label: "Pressé au total", value: Fmt.bytes(settings.totalCleaned)),
                    DoctorRow(label: "Optimisations lancées", value: "\(settings.optimizeRuns)"),
                    DoctorRow(label: "Apps désinstallées", value: "\(settings.appsRemoved)"),
                    DoctorRow(label: "Corbeille", value: fda ? Fmt.bytes(trashSize) : "Inconnue (accès requis)"),
                ]),
            ]
            self.lastRun = Date()
            self.loading = false
        }
    }

    var report: String {
        var lines = ["Bilan Lemon — \(Fmt.shortDate(Date()))", ""]
        if issues.isEmpty { lines.append("Aucun problème détecté.") }
        issues.forEach { lines.append("• \($0.text)") }
        for s in sections {
            lines.append("")
            lines.append(s.title.uppercased())
            s.rows.forEach { lines.append("  \($0.label) : \($0.value)") }
        }
        return lines.joined(separator: "\n")
    }
}

private extension String {
    func ifEmpty(_ fallback: String) -> String { isEmpty ? fallback : self }
}

struct DoctorView: View {
    @Bindable var model: DoctorModel
    @Environment(SystemMonitor.self) private var monitor
    @Environment(Router.self) private var router

    var body: some View {
        AgrumeScreen {
            ScreenHeader(eyebrow: "Bilan de santé · \(monitor.machine.hostName)",
                         title: headline, actionsBelow: true) {
                Button("Actualiser") { model.refresh(monitor: monitor) }
                    .buttonStyle(.agrume(.secondary))
                    .disabled(model.loading)
                Button(model.copied ? "Copié !" : "Copier le rapport") {
                    FileRemover.copyPath(model.report)
                    model.copied = true
                    Task { try? await Task.sleep(for: .seconds(2)); model.copied = false }
                }
                .buttonStyle(.agrume(.primary))
            }

            if !model.issues.isEmpty {
                VStack(spacing: 0) {
                    ForEach(Array(model.issues.enumerated()), id: \.element.id) { index, issue in
                        HStack(spacing: 16) {
                            Text("\(index + 1)")
                                .font(.display(.numeral))
                                .foregroundStyle(issue.level == .bad ? Agrume.danger : Agrume.amberNumeral)
                                .frame(width: 24, alignment: .leading)
                            Text(issue.text).font(.ui(15)).foregroundStyle(Agrume.ink)
                                .fixedSize(horizontal: false, vertical: true)
                                .padding(.vertical, 10)
                            Spacer(minLength: 8)
                            if let s = issue.section {
                                Button("Aller à \(s.title)") { router.section = s }.buttonStyle(.agrume(.tonal, .mini))
                            } else if issue.opensFullDiskAccess {
                                Button("Ouvrir Réglages") { Permissions.openFullDiskAccessSettings() }.buttonStyle(.agrume(.tonal, .mini))
                            }
                        }
                        .frame(minHeight: 58)
                        .overlay(alignment: .bottom) { Hairline() }
                    }
                }
                .overlay(alignment: .top) { Hairline() }
                .padding(.top, 28)
            }

            Grid(alignment: .topLeading, horizontalSpacing: 32) {
                GridRow {
                    ForEach(columns, id: \.title) { column in
                        VStack(alignment: .leading, spacing: 0) {
                            SectionTitle(text: column.title) {
                                if column.title == "Sécurité" && column.rows.allSatisfy({ $0.level == .ok }) {
                                    Text("tout est actif").font(.ui(12, .semibold)).foregroundStyle(Agrume.leaf)
                                }
                            }
                            .padding(.bottom, 2)
                            ForEach(column.rows) { row in
                                KeyValueRow(label: row.label, value: row.value, valueColor: color(for: row))
                                    .textSelection(.enabled)
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .topLeading)
                    }
                }
            }
            .padding(.top, 28)
        }
        .onAppear { if model.lastRun == nil { model.refresh(monitor: monitor) } }
    }

    private var headline: String {
        if model.loading && model.sections.isEmpty { return "Auscultation…" }
        return model.issues.isEmpty ? "Tout est au vert." : "\(Fmt.plural(model.issues.count, "point")) à surveiller."
    }

    /// Trois colonnes comme la maquette : Système, Sécurité (+ permissions), Lemon.
    private var columns: [(title: String, rows: [DoctorRow])] {
        var system: [DoctorRow] = [], security: [DoctorRow] = [], lemon: [DoctorRow] = []
        for s in model.sections {
            switch s.title {
            case "Système": system += s.rows
            case "Sécurité", "Permissions": security += s.rows
            default: lemon += s.rows
            }
        }
        return [("Système", system), ("Sécurité", security), ("Lemon", lemon)].filter { !$0.rows.isEmpty }
    }

    private func color(for row: DoctorRow) -> Color {
        if row.label == "Pressé au total" { return Agrume.leaf }
        switch row.level {
        case .bad: return Agrume.danger
        case .warn: return Agrume.amberValue
        default: return Agrume.ink
        }
    }

}
