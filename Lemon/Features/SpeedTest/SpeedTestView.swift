import SwiftUI

/// Connexion (test de débit) — non maquetté : même système que les écrans « C · … ».
struct SpeedTestView: View {
    @Bindable var model: SpeedTestModel

    var body: some View {
        AgrumeScreen {
            ScreenHeader(eyebrow: "Connexion · test de débit", title: headline, subtitle: subline) {
                if model.isRunning {
                    Button("Arrêter") { model.cancel() }
                        .buttonStyle(.agrume(.secondary))
                        .keyboardShortcut(.cancelAction)
                } else {
                    Button(model.last == nil ? "Lancer le test" : "Relancer le test") { model.start() }
                        .buttonStyle(.agrume(.primary))
                        .keyboardShortcut(.defaultAction)
                }
            }

            if model.isRunning {
                ProportionBar(segments: [
                    ProportionSegment(id: "done", value: model.progress, color: Agrume.juice),
                    ProportionSegment(id: "rest", value: 1 - model.progress, color: Agrume.restTrack),
                ], height: 10)
                .padding(.top, 24)
            }

            if model.isRunning || model.last != nil {
                Grid(horizontalSpacing: 16) {
                    GridRow {
                        downloadCard
                        uploadCard
                        StatCard(title: "Latence", value: shown?.idleLatency.map(Fmt.milliseconds) ?? "—",
                                 note: shown?.loadedLatency.map { "\(Fmt.milliseconds($0)) en charge" } ?? "Au repos")
                        StatCard(title: "Réactivité", value: shown?.responsiveness?.title ?? "—",
                                 note: shown?.rpm.map { "\(Int($0.rounded())) allers-retours / min" } ?? "Sous charge")
                    }
                }
                .padding(.top, 30)
            }

            HStack(alignment: .top, spacing: 40) {
                if !model.isRunning, let last = model.last {
                    UsageList(result: last).frame(maxWidth: .infinity, alignment: .topLeading)
                }
                if !model.history.isEmpty {
                    HistoryList(model: model).frame(maxWidth: .infinity, alignment: .topLeading)
                }
            }
            .padding(.top, 30)

            Text(footnoteText)
                .font(.ui(12)).foregroundStyle(Agrume.inkMuted)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 24)
        }
    }

    // MARK: En-tête

    private var headline: String {
        switch model.phase {
        case .download: "↓ \(Fmt.bitrate(model.liveDown))"
        case .upload: "↑ \(Fmt.bitrate(model.liveUp))"
        case .connecting: "Préparation du test…"
        case .failed: "Le test n'a pas abouti."
        case .idle: model.last.map { "\(Fmt.bitrate($0.download))." } ?? "Quelle vitesse ?"
        }
    }

    private var subline: String {
        switch model.phase {
        case .connecting: "Recherche du serveur le plus proche et mesure de la latence au repos."
        case .download: "Téléchargement en cours depuis les serveurs d'Apple…"
        case .upload: "Envoi en cours vers les serveurs d'Apple…"
        case .failed(let message): message
        case .idle:
            if let last = model.last {
                ["Envoi \(Fmt.bitrate(last.upload))", last.interface, Fmt.relative(last.date),
                 last.responsiveness.map { "réactivité \($0.title.lowercased())" }]
                    .compactMap { $0 }.joined(separator: " · ")
            } else {
                "Débit descendant, débit montant et réactivité de la ligne, mesurés en une vingtaine de secondes."
            }
        }
    }

    // MARK: Cartes

    /// Pendant un test, on n'affiche que les mesures du test en cours.
    private var shown: SpeedTestResult? { model.isRunning ? nil : model.last }

    private var downloadCard: some View {
        let live = model.phase == .download
        let value = live ? model.liveDown : (shown?.download ?? 0)
        return StatCard(title: "Téléchargement",
                        value: live || shown != nil ? Fmt.bitrate(value) : "—",
                        fraction: live || shown != nil ? Fmt.speedFraction(value) : 0,
                        note: live ? "En direct" : (shown == nil ? "En attente" : "Débit descendant"))
    }

    private var uploadCard: some View {
        let live = model.phase == .upload
        let value = live ? model.liveUp : (shown?.upload ?? 0)
        return StatCard(title: "Envoi",
                        value: live || shown != nil ? Fmt.bitrate(value) : "—",
                        fraction: live || shown != nil ? Fmt.speedFraction(value) : 0,
                        note: live ? "En direct" : (shown == nil ? "En attente" : "Débit montant"))
    }

    private var footnoteText: String {
        var text = "Mesure réalisée avec networkQuality, l'outil intégré à macOS, sur les serveurs d'Apple. Un test échange plusieurs centaines de mégaoctets : évitez-le sur un forfait mobile limité."
        if let last = model.last, !model.isRunning {
            text += " Dernier test : \(Fmt.bytes(last.bytesTransferred)) échangés"
            if let server = last.server { text += " avec \(server)" }
            text += "."
        }
        return text
    }
}

// MARK: - Usages

/// Ce que la connexion permet, traduit en usages concrets.
private struct UsageList: View {
    let result: SpeedTestResult

    private struct Usage: Identifiable {
        let id: String
        let ok: Bool
        let detail: String
    }

    private var usages: [Usage] {
        let down = result.download / 1_000_000
        let up = result.upload / 1_000_000
        let latency = result.idleLatency ?? .infinity
        let rpm = result.rpm ?? 0
        return [
            Usage(id: "Navigation et e-mails", ok: down >= 5,
                  detail: down >= 5 ? "Pages et messages s'affichent sans attendre." : "Les pages lourdes risquent de traîner."),
            Usage(id: "Streaming 4K", ok: down >= 25,
                  detail: down >= 25 ? "Assez de débit pour la vidéo en très haute définition." : "Préférez la HD : la 4K demande environ 25 Mb/s."),
            Usage(id: "Visioconférence", ok: down >= 5 && up >= 3 && rpm >= 200,
                  detail: up < 3 ? "L'envoi est un peu juste pour une image nette." :
                    (rpm < 200 ? "La ligne réagit mal sous charge : risque de saccades." : "Image et son devraient rester fluides.")),
            Usage(id: "Jeu en ligne", ok: latency <= 40 && rpm >= 200,
                  detail: latency > 40 ? "Latence un peu élevée pour les jeux nerveux." :
                    (rpm < 200 ? "La latence grimpe quand la ligne est occupée." : "Latence faible, la partie restera réactive.")),
            Usage(id: "Sauvegardes et gros envois", ok: up >= 20,
                  detail: up >= 20 ? "Les envois vers le cloud iront bon train." : "Les gros envois prendront du temps."),
        ]
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            SectionTitle("Ce que permet votre connexion")
            ForEach(usages) { usage in
                HStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(usage.id).font(.ui(14, .medium))
                        Text(usage.detail).font(.ui(12)).foregroundStyle(Agrume.inkMuted)
                    }
                    Spacer()
                    Tag(text: usage.ok ? "Fluide" : "Juste", tone: usage.ok ? .leaf : .amber)
                }
                .padding(.vertical, 9)
                .overlay(alignment: .top) { Hairline() }
            }
        }
    }
}

// MARK: - Historique

private struct HistoryList: View {
    @Bindable var model: SpeedTestModel
    private static let fr = Locale(identifier: "fr_FR")

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            SectionTitle(text: "Historique") {
                Button("Tout effacer") { model.clearHistory() }
                    .buttonStyle(.agrume(.link))
                    .disabled(model.isRunning)
            }
            ForEach(model.history) { r in
                HStack(spacing: 12) {
                    Text(r.date.formatted(.dateTime.day().month(.abbreviated).hour().minute().locale(Self.fr)))
                        .font(.ui(13)).foregroundStyle(Agrume.inkSoft)
                        .frame(width: 120, alignment: .leading)
                    Text(r.interface).font(.ui(12)).foregroundStyle(Agrume.inkMuted).lineLimit(1)
                    Spacer()
                    Text("↓ \(Fmt.bitrate(r.download))").font(.ui(13, .semibold)).monospacedDigit()
                    Text("↑ \(Fmt.bitrate(r.upload))").font(.ui(13)).monospacedDigit().foregroundStyle(Agrume.inkSoft)
                }
                .frame(height: 36)
                .overlay(alignment: .top) { Hairline() }
                .contextMenu {
                    Button("Supprimer ce test") { model.remove(r) }.disabled(model.isRunning)
                }
            }
        }
    }
}
