import SwiftUI

/// Accueil « Nettoyer » — maquette « C · Agrume ».
struct CleanHome: View {
    @Bindable var model: CleanModel
    var analyze: AnalyzeModel
    @Environment(SystemMonitor.self) private var monitor
    @Environment(LemonSettings.self) private var settings
    @State private var showsInspected = false

    private let macName = Host.current().localizedName ?? "Ce Mac"

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 10) {
                Text(macName).font(.ui(13, .medium)).foregroundStyle(Agrume.inkMuted)
                if !model.hasFullDiskAccess {
                    AlertPill(text: "Accès disque limité · Activer", symbol: "shield") {
                        Permissions.openFullDiskAccessSettings()
                    }
                    .help("Sans l'accès complet au disque, Lemon ne peut pas atteindre la plupart des caches système.")
                }
            }

            VStack(alignment: .leading, spacing: -22) {
                Text(Fmt.bytes(monitor.disk.available)).contentTransition(.numericText())
                Text("libres.")
            }
            .displayStyle(.hero)
            .lineLimit(1)
            .minimumScaleFactor(0.5)
            .padding(.top, 22)
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isHeader)

            Group {
                if settings.totalCleaned > 0 {
                    Text("\(Fmt.bytes(settings.totalCleaned)) déjà pressés avec Lemon.")
                        .font(.ui(18, .semibold)).foregroundStyle(Agrume.leaf)
                } else {
                    Text("Caches, journaux et restes d'apps. Rien ne part sans vous.")
                        .font(.ui(18)).foregroundStyle(Agrume.inkSoft)
                }
            }
            // La boîte de ligne de Bricolage à 96 pt dépasse l'interligne 0,95 de la maquette : on compense.
            .padding(.top, -2)

            HStack(spacing: 12) {
                Button("Analyser mon Mac") { model.scan() }
                    .buttonStyle(.agrume(.primary, .large))
                    .keyboardShortcut(.defaultAction)
                Button("Ce que Lemon inspecte") { showsInspected.toggle() }
                    .buttonStyle(.agrume(.secondary, .large))
                    .popover(isPresented: $showsInspected, arrowEdge: .bottom) { InspectedList() }
            }
            .padding(.top, 30)

            Spacer(minLength: 32)

            HomeFolderBreakdown(analyze: analyze)
        }
        .padding(Agrume.Space.heroInsets)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(alignment: .topTrailing) {
            SliceDecor()
                .frame(width: 380, height: 380)
                .offset(x: 90, y: -70)
        }
        .clipped()
        .background(Agrume.paper)
        .foregroundStyle(Agrume.ink)
    }
}

// MARK: - Dossier personnel

/// Barre de proportion du dossier personnel : les trois plus gros dossiers + « Autres ».
private struct HomeFolderBreakdown: View {
    var analyze: AnalyzeModel

    private var isHome: Bool { analyze.trail == [homePath] }

    private var parts: [(name: String, size: Int64)] {
        // Pendant la mesure, les dossiers non mesurés valent 0 : on attend la fin pour ne rien afficher de faux.
        guard isHome, !analyze.isScanning else { return [] }
        let sorted = analyze.entries.sorted { $0.size > $1.size }
        let top = sorted.prefix(3).map { (FileManager.default.displayName(atPath: $0.path), $0.size) }
        let rest = sorted.dropFirst(3).reduce(Int64(0)) { $0 + $1.size }
        return top + (rest > 0 ? [("Autres", rest)] : [])
    }

    var body: some View {
        let parts = parts
        let colors = Agrume.juiceScale.prefix(3) + [Agrume.rest]
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline) {
                Text("Dossier personnel").font(.ui(13, .semibold)).accessibilityAddTraits(.isHeader)
                Spacer()
                Text(isHome && !analyze.isScanning ? Fmt.bytes(analyze.currentTotal) : "Mesure en cours…")
                    .font(.ui(13)).foregroundStyle(Agrume.inkMuted).monospacedDigit()
            }

            if parts.isEmpty {
                RoundedRectangle(cornerRadius: Agrume.Radius.bar).fill(Agrume.restTrack)
                    .frame(height: 14).padding(.top, 12)
            } else {
                ProportionBar(segments: parts.enumerated().map { i, p in
                    ProportionSegment(id: p.name, value: Double(p.size), color: colors[i])
                })
                .padding(.top, 12)

                LazyVGrid(columns: Array(repeating: GridItem(.flexible(minimum: 0), spacing: 16, alignment: .leading), count: 4),
                          alignment: .leading, spacing: 16) {
                    ForEach(Array(parts.enumerated()), id: \.offset) { i, p in
                        LegendItem(color: colors[i], title: p.name, value: Fmt.bytes(p.size))
                    }
                }
                .padding(.top, 16)
            }
        }
        .onAppear {
            // Mesure en lecture seule du dossier personnel (même source que « Espace disque »).
            if isHome { analyze.start() }
        }
    }
}

// MARK: - Ce que Lemon inspecte

private struct InspectedList: View {
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                Text("Ce que Lemon inspecte").displayStyle(.section).padding(.bottom, 10)
                ForEach(CleanCategory.allCases) { c in
                    VStack(alignment: .leading, spacing: 2) {
                        Text(c.title).font(.ui(14, .semibold)).foregroundStyle(Agrume.ink)
                        Text(c.subtitle).font(.ui(12)).foregroundStyle(Agrume.inkMuted)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(.vertical, 10)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .overlay(alignment: .top) { Hairline() }
                }
                Text("Rien n'est supprimé sans votre accord.")
                    .font(.ui(12)).foregroundStyle(Agrume.inkMuted).padding(.top, 10)
            }
            .padding(20)
        }
        .frame(width: 360, height: 460)
        .background(Agrume.paper)
    }
}
