import SwiftUI

struct SpeedTestView: View {
    @Bindable var model: SpeedTestModel
    private let columns = [GridItem(.adaptive(minimum: 230), spacing: 16, alignment: .top)]

    var body: some View {
        ScreenScroll {
            hero
            if model.isRunning || model.last != nil {
                LazyVGrid(columns: columns, alignment: .leading, spacing: 16) {
                    downloadTile
                    uploadTile
                    latencyTile
                    responsivenessTile
                }
            }
            if !model.isRunning, let last = model.last {
                UsageCard(result: last)
            }
            if !model.history.isEmpty {
                HistoryCard(model: model)
            }
            footnote
        }
    }

    // MARK: En-tête

    private var hero: some View {
        HeroPanel {
            HStack(spacing: 28) {
                SliceGauge(progress: gaugeValue, tint: gaugeTint, spinning: model.phase == .connecting)
                    .frame(width: 140, height: 140)
                VStack(alignment: .leading, spacing: 8) {
                    Text("TEST DE DÉBIT").font(.rounded(12, .bold)).tracking(1).foregroundStyle(Citrus.leafDeep)
                    headline
                    Text(subline).font(.rounded(14)).foregroundStyle(Citrus.inkSoft)
                        .fixedSize(horizontal: false, vertical: true)
                    controls.padding(.top, 6)
                }
                Spacer()
            }
        }
    }

    @ViewBuilder private var headline: some View {
        switch model.phase {
        case .download, .upload:
            let parts = Fmt.bitrateParts(model.phase == .download ? model.liveDown : model.liveUp)
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Image(systemName: model.phase == .download ? "arrow.down" : "arrow.up")
                    .font(.system(size: 22, weight: .bold)).foregroundStyle(gaugeTint.deep)
                Text(parts.value).font(.rounded(38, .bold)).monospacedDigit().foregroundStyle(Citrus.ink)
                    .contentTransition(.numericText())
                Text(parts.unit).font(.rounded(16, .semibold)).foregroundStyle(Citrus.inkSoft)
            }
            .animation(.snappy, value: parts.value)
        case .connecting:
            Text("Préparation du test…").font(.rounded(30, .bold)).foregroundStyle(Citrus.ink)
        case .failed:
            Text("Le test n'a pas abouti").font(.rounded(30, .bold)).foregroundStyle(Citrus.ink)
        case .idle:
            if let last = model.last {
                HStack(alignment: .firstTextBaseline, spacing: 14) {
                    speedPair(symbol: "arrow.down", value: last.download, tint: Citrus.sky)
                    speedPair(symbol: "arrow.up", value: last.upload, tint: Citrus.orange)
                }
            } else {
                Text("Quelle vitesse pour votre connexion ?").font(.rounded(30, .bold)).foregroundStyle(Citrus.ink)
            }
        }
    }

    private func speedPair(symbol: String, value: Double, tint: Color) -> some View {
        let parts = Fmt.bitrateParts(value)
        return HStack(alignment: .firstTextBaseline, spacing: 5) {
            Image(systemName: symbol).font(.system(size: 18, weight: .bold)).foregroundStyle(tint.deep)
            Text(parts.value).font(.rounded(32, .bold)).monospacedDigit().foregroundStyle(Citrus.ink)
            Text(parts.unit).font(.rounded(14, .semibold)).foregroundStyle(Citrus.inkSoft)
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
                [last.interface, Fmt.relative(last.date), last.responsiveness.map { "réactivité \($0.title.lowercased())" }]
                    .compactMap { $0 }.joined(separator: " · ")
            } else {
                "Débit descendant, débit montant et réactivité de la ligne, mesurés en une vingtaine de secondes."
            }
        }
    }

    @ViewBuilder private var controls: some View {
        if model.isRunning {
            VStack(alignment: .leading, spacing: 10) {
                JuiceBar(value: model.progress, tint: gaugeTint).frame(maxWidth: 320)
                Button { model.cancel() } label: { Label("Arrêter", systemImage: "stop.fill") }
                    .buttonStyle(.peel)
                    .keyboardShortcut(.cancelAction)
            }
        } else {
            Button { model.start() } label: {
                Label(model.last == nil ? "Lancer le test" : "Relancer le test", systemImage: "play.fill")
            }
            .buttonStyle(.zest)
            .keyboardShortcut(.defaultAction)
        }
    }

    private var gaugeValue: Double {
        switch model.phase {
        case .connecting: 0.15
        case .download: Fmt.speedFraction(model.liveDown)
        case .upload: Fmt.speedFraction(model.liveUp)
        case .failed: 0
        case .idle: model.last.map { Fmt.speedFraction($0.download) } ?? 0.3
        }
    }

    private var gaugeTint: Color {
        switch model.phase {
        case .upload: Citrus.orange
        case .failed: Citrus.bloodOrange
        case .idle where model.last != nil: Citrus.leaf
        default: Citrus.sky
        }
    }

    // MARK: Tuiles

    /// Pendant un test, on n'affiche que les mesures du test en cours.
    private var shown: SpeedTestResult? { model.isRunning ? nil : model.last }

    private var downloadTile: some View {
        let live = model.phase == .download
        return MetricTile(title: "Téléchargement", symbol: "arrow.down", tint: Citrus.sky,
                          value: live ? Fmt.bitrate(model.liveDown) : (shown.map { Fmt.bitrate($0.download) } ?? "—"),
                          caption: live ? "En direct" : (shown == nil ? "En attente" : "Débit descendant"),
                          samples: model.downSamples)
    }

    private var uploadTile: some View {
        let live = model.phase == .upload
        return MetricTile(title: "Envoi", symbol: "arrow.up", tint: Citrus.orange,
                          value: live ? Fmt.bitrate(model.liveUp) : (shown.map { Fmt.bitrate($0.upload) } ?? "—"),
                          caption: live ? "En direct" : (shown == nil ? "En attente" : "Débit montant"),
                          samples: model.upSamples)
    }

    private var latencyTile: some View {
        MetricTile(title: "Latence", symbol: "timer", tint: Citrus.bergamot,
                   value: shown?.idleLatency.map(Fmt.milliseconds) ?? "—",
                   caption: shown?.loadedLatency.map { "Au repos · \(Fmt.milliseconds($0)) en charge" } ?? "Temps de réponse au repos")
    }

    private var responsivenessTile: some View {
        MetricTile(title: "Réactivité", symbol: "waveform.path", tint: Citrus.fingerLime,
                   value: shown?.responsiveness?.title ?? "—",
                   caption: shown?.rpm.map { "\(Int($0.rounded())) allers-retours par minute sous charge" } ?? "Tenue de la ligne quand elle est chargée")
    }

    private var footnote: some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: "info.circle").foregroundStyle(Citrus.inkFaint)
            Text(footnoteText).font(.rounded(11.5)).foregroundStyle(Citrus.inkFaint)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, 4)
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

// MARK: - Composants

private struct MetricTile: View {
    let title: String
    let symbol: String
    let tint: Color
    let value: String
    let caption: String
    var samples: [Double] = []

    var body: some View {
        Card(padding: 16) {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 10) {
                    IconChip(symbol: symbol, tint: tint, size: 28)
                    Text(title).font(.rounded(13, .semibold)).foregroundStyle(Citrus.inkSoft)
                }
                Text(value).font(.rounded(24, .bold)).monospacedDigit().foregroundStyle(Citrus.ink)
                    .contentTransition(.numericText())
                    .animation(.snappy, value: value)
                if samples.count > 1 {
                    Sparkline(values: samples, tint: tint).frame(height: 34)
                }
                Text(caption).font(.rounded(11.5)).foregroundStyle(Citrus.inkSoft)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

/// Ce que la connexion permet, traduit en usages concrets.
private struct UsageCard: View {
    let result: SpeedTestResult

    private struct Usage: Identifiable {
        let id: String
        let symbol: String
        let ok: Bool
        let detail: String
    }

    private var usages: [Usage] {
        let down = result.download / 1_000_000
        let up = result.upload / 1_000_000
        let latency = result.idleLatency ?? .infinity
        let rpm = result.rpm ?? 0
        return [
            Usage(id: "Navigation et e-mails", symbol: "safari", ok: down >= 5,
                  detail: down >= 5 ? "Pages et messages s'affichent sans attendre." : "Les pages lourdes risquent de traîner."),
            Usage(id: "Streaming 4K", symbol: "play.tv", ok: down >= 25,
                  detail: down >= 25 ? "Assez de débit pour la vidéo en très haute définition." : "Préférez la HD : la 4K demande environ 25 Mb/s."),
            Usage(id: "Visioconférence", symbol: "video", ok: down >= 5 && up >= 3 && rpm >= 200,
                  detail: up < 3 ? "L'envoi est un peu juste pour une image nette." :
                    (rpm < 200 ? "La ligne réagit mal sous charge : risque de saccades." : "Image et son devraient rester fluides.")),
            Usage(id: "Jeu en ligne", symbol: "gamecontroller", ok: latency <= 40 && rpm >= 200,
                  detail: latency > 40 ? "Latence un peu élevée pour les jeux nerveux." :
                    (rpm < 200 ? "La latence grimpe quand la ligne est occupée." : "Latence faible, la partie restera réactive.")),
            Usage(id: "Sauvegardes et gros envois", symbol: "icloud.and.arrow.up", ok: up >= 20,
                  detail: up >= 20 ? "Les envois vers le cloud iront bon train." : "Les gros envois prendront du temps."),
        ]
    }

    var body: some View {
        Card {
            VStack(alignment: .leading, spacing: 12) {
                SectionLabel(text: "Ce que permet votre connexion")
                ForEach(usages) { usage in
                    HStack(spacing: 12) {
                        IconChip(symbol: usage.symbol, tint: usage.ok ? Citrus.leaf : Citrus.orange, size: 28)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(usage.id).font(.rounded(13, .semibold)).foregroundStyle(Citrus.ink)
                            Text(usage.detail).font(.rounded(12)).foregroundStyle(Citrus.inkSoft)
                        }
                        Spacer()
                        Image(systemName: usage.ok ? "checkmark.circle.fill" : "exclamationmark.circle.fill")
                            .foregroundStyle(usage.ok ? Citrus.leaf : Citrus.orange)
                    }
                }
            }
        }
    }
}

private struct HistoryCard: View {
    @Bindable var model: SpeedTestModel
    private static let fr = Locale(identifier: "fr_FR")

    var body: some View {
        Card {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    SectionLabel(text: "Historique", trailing: Fmt.plural(model.history.count, "test"))
                    Button("Tout effacer") { model.clearHistory() }
                        .buttonStyle(.zest(.quiet, compact: true))
                        .disabled(model.isRunning)
                }
                if model.history.count > 1 {
                    let downs = model.history.reversed().map(\.download)
                    let ups = model.history.reversed().map(\.upload)
                    let peak = max((downs + ups).max() ?? 1, 1)
                    ZStack {
                        Sparkline(values: downs, maxValue: peak, tint: Citrus.sky)
                        Sparkline(values: ups, maxValue: peak, tint: Citrus.orange)
                    }
                    .frame(height: 50)
                }
                VStack(spacing: 0) {
                    ForEach(model.history) { result in
                        row(result)
                        if result.id != model.history.last?.id { Divider().overlay(Citrus.line) }
                    }
                }
            }
        }
    }

    private func row(_ r: SpeedTestResult) -> some View {
        HStack(spacing: 12) {
            Text(r.date.formatted(.dateTime.day().month(.abbreviated).hour().minute().locale(Self.fr)))
                .font(.rounded(12.5)).foregroundStyle(Citrus.inkSoft)
                .frame(width: 130, alignment: .leading)
            Pill(text: r.interface, tint: Citrus.bergamot)
            Spacer()
            value("arrow.down", Fmt.bitrate(r.download), Citrus.sky)
            value("arrow.up", Fmt.bitrate(r.upload), Citrus.orange)
            value("timer", r.idleLatency.map(Fmt.milliseconds) ?? "—", Citrus.bergamot)
                .frame(width: 70, alignment: .trailing)
            RoundIconButton(symbol: "trash", help: "Supprimer ce test") { model.remove(r) }
                .disabled(model.isRunning)
        }
        .padding(.vertical, 7)
    }

    private func value(_ symbol: String, _ text: String, _ tint: Color) -> some View {
        HStack(spacing: 4) {
            Image(systemName: symbol).font(.system(size: 10, weight: .bold)).foregroundStyle(tint.deep)
            Text(text).font(.rounded(12.5, .semibold)).monospacedDigit().foregroundStyle(Citrus.ink)
        }
        .frame(minWidth: 96, alignment: .trailing)
    }
}
