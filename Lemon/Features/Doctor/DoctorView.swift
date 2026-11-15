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
                issues.append(DoctorIssue(text: "Allumé depuis \(Fmt.duration(uptime)). Un redémarrage libère souvent des processus bloqués.", level: .info))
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
                    DoctorRow(label: "Allumé depuis", value: Fmt.duration(uptime)),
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
        ScreenScroll {
            HeroPanel {
                HStack(spacing: 24) {
                    SliceGauge(progress: score, tint: score > 0.8 ? Citrus.leaf : Citrus.orange, spinning: model.loading)
                        .frame(width: 110, height: 110)
                    VStack(alignment: .leading, spacing: 6) {
                        Text("BILAN DE SANTÉ").font(.rounded(12, .bold)).tracking(1).foregroundStyle(Citrus.leafDeep)
                        Text(model.loading ? "Auscultation…" : (model.issues.isEmpty ? "Tout est au vert" : Fmt.plural(model.issues.count, "point à surveiller", "points à surveiller")))
                            .font(.rounded(28, .bold)).foregroundStyle(Citrus.ink)
                        Text("Un instantané de votre Mac et de Lemon, à partager si vous signalez un problème.")
                            .font(.rounded(14)).foregroundStyle(Citrus.inkSoft)
                        HStack(spacing: 10) {
                            Button { model.refresh(monitor: monitor) } label: { Label("Actualiser", systemImage: "arrow.clockwise") }
                                .buttonStyle(.zest)
                            Button {
                                FileRemover.copyPath(model.report)
                                model.copied = true
                                Task { try? await Task.sleep(for: .seconds(2)); model.copied = false }
                            } label: { Label(model.copied ? "Copié !" : "Copier le rapport", systemImage: model.copied ? "checkmark" : "doc.on.doc") }
                                .buttonStyle(.peel)
                        }
                        .padding(.top, 6)
                    }
                    Spacer()
                }
            }

            if !model.issues.isEmpty {
                Card {
                    VStack(alignment: .leading, spacing: 12) {
                        SectionLabel(text: "Problèmes détectés")
                        ForEach(model.issues) { issue in
                            HStack(alignment: .top, spacing: 10) {
                                levelIcon(issue.level)
                                Text(issue.text).font(.rounded(13)).foregroundStyle(Citrus.ink).fixedSize(horizontal: false, vertical: true)
                                Spacer()
                                if let s = issue.section {
                                    Button("Aller à \(s.title)") { router.section = s }.buttonStyle(.zest(.secondary, compact: true))
                                } else if issue.opensFullDiskAccess {
                                    Button("Ouvrir Réglages") { Permissions.openFullDiskAccessSettings() }.buttonStyle(.zest(.secondary, compact: true))
                                }
                            }
                        }
                    }
                }
            }

            LazyVGrid(columns: [GridItem(.adaptive(minimum: 380), spacing: 16, alignment: .top)], alignment: .leading, spacing: 16) {
                ForEach(model.sections, id: \.title) { section in
                    Card {
                        VStack(alignment: .leading, spacing: 10) {
                            SectionLabel(text: section.title)
                            ForEach(section.rows) { row in
                                HStack(spacing: 8) {
                                    levelIcon(row.level)
                                    Text(row.label).font(.rounded(12.5)).foregroundStyle(Citrus.inkSoft)
                                    Spacer()
                                    Text(row.value).font(.rounded(12.5, .semibold)).foregroundStyle(Citrus.ink)
                                        .multilineTextAlignment(.trailing).textSelection(.enabled)
                                        .fixedSize(horizontal: false, vertical: true)
                                }
                            }
                        }
                    }
                }
            }
        }
        .onAppear { if model.lastRun == nil { model.refresh(monitor: monitor) } }
    }

    private var score: Double {
        guard !model.sections.isEmpty else { return 0.3 }
        let bad = model.issues.filter { $0.level == .bad }.count
        let warn = model.issues.filter { $0.level == .warn }.count
        return max(0.1, 1 - Double(bad) * 0.3 - Double(warn) * 0.12)
    }

    @ViewBuilder private func levelIcon(_ level: DoctorRow.Level) -> some View {
        switch level {
        case .ok: Image(systemName: "checkmark.circle.fill").foregroundStyle(Citrus.leaf)
        case .warn: Image(systemName: "exclamationmark.circle.fill").foregroundStyle(Citrus.orange)
        case .bad: Image(systemName: "xmark.octagon.fill").foregroundStyle(Citrus.bloodOrange)
        case .info: Image(systemName: "info.circle").foregroundStyle(Citrus.inkFaint)
        }
    }
}
