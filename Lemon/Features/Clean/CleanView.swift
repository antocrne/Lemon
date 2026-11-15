import SwiftUI

struct CleanView: View {
    @Bindable var model: CleanModel
    @Environment(SystemMonitor.self) private var monitor
    @Environment(LemonSettings.self) private var settings

    var body: some View {
        ScreenScroll {
            if !model.hasFullDiskAccess { PermissionBanner() }
            hero
            switch model.phase {
            case .idle: CategoryOverview()
            case .scanning: scanningList
            case .review: CleanReview(model: model)
            case .cleaning: EmptyView()
            case .done: if let result = model.result { CleanResultView(result: result) }
            }
        }
    }

    // MARK: En-tête

    private var hero: some View {
        HeroPanel {
            HStack(alignment: .center, spacing: 28) {
                SliceGauge(progress: gaugeProgress, tint: model.phase == .done ? Citrus.leaf : Citrus.lemon,
                           spinning: model.phase == .scanning)
                    .frame(width: 150, height: 150)
                VStack(alignment: .leading, spacing: 8) {
                    Text(eyebrow)
                        .font(.rounded(12, .bold)).tracking(1)
                        .foregroundStyle(Citrus.leafDeep)
                    Text(headline)
                        .font(.rounded(30, .bold))
                        .foregroundStyle(Citrus.ink)
                        .contentTransition(.numericText())
                    Text(subline)
                        .font(.rounded(14))
                        .foregroundStyle(Citrus.inkSoft)
                        .lineLimit(2)
                    HStack(spacing: 10) { actions }.padding(.top, 6)
                }
                Spacer(minLength: 0)
                if model.phase == .idle && settings.totalCleaned > 0 { lifetimeStats }
            }
        }
    }

    private var gaugeProgress: Double {
        switch model.phase {
        case .idle: monitor.disk.usedFraction
        case .scanning, .cleaning: model.fraction
        case .review: model.totalFound > 0 ? Double(model.totalSelected) / Double(model.totalFound) : 0
        case .done: 1
        }
    }

    private var eyebrow: String {
        switch model.phase {
        case .idle: "NETTOYAGE"
        case .scanning: "RÉCOLTE EN COURS"
        case .review: "À VÉRIFIER"
        case .cleaning: "PRESSAGE"
        case .done: "TERMINÉ"
        }
    }

    private var headline: String {
        switch model.phase {
        case .idle: "Un Mac frais comme un zeste"
        case .scanning: model.totalFound > 0 ? "\(Fmt.bytes(model.totalFound)) trouvés" : "On cherche les pépins…"
        case .review: "\(Fmt.bytes(model.totalFound)) à presser"
        case .cleaning: "On presse…"
        case .done:
            if let r = model.result, r.freed > 0 {
                r.mode == .trash ? "\(Fmt.bytes(r.freed)) à la Corbeille" : "\(Fmt.bytes(r.freed)) libérés"
            } else { "Rien à presser" }
        }
    }

    private var subline: String {
        switch model.phase {
        case .idle:
            "Caches, journaux, installateurs et restes d'apps. Rien n'est supprimé sans votre accord."
        case .scanning, .cleaning:
            model.status
        case .review:
            "\(Fmt.plural(model.items.count, "élément")) · \(Fmt.plural(model.categories.count, "catégorie")) · \(Fmt.plural(model.selectedCount, "sélectionné"))"
        case .done:
            model.result.map { r in
                let skipped = r.issues.count
                return "\(Fmt.plural(r.cleanedItems, "élément nettoyé", "éléments nettoyés"))" + (skipped > 0 ? " · \(skipped) ignorés" : "")
            } ?? ""
        }
    }

    @ViewBuilder private var actions: some View {
        switch model.phase {
        case .idle:
            Button { model.scan() } label: { Label("Analyser", systemImage: "sparkle.magnifyingglass") }
                .buttonStyle(.zest)
                .keyboardShortcut(.defaultAction)
        case .scanning, .cleaning:
            Button("Annuler") { model.cancel() }.buttonStyle(.peel)
        case .review:
            Button {
                model.clean()
            } label: {
                Label(settings.removalMode == .trash
                      ? "Mettre à la Corbeille · \(Fmt.bytes(model.totalSelected))"
                      : "Presser · \(Fmt.bytes(model.totalSelected))",
                      systemImage: settings.removalMode == .trash ? "trash" : "drop.fill")
            }
            .buttonStyle(.zest)
            .disabled(model.selected.isEmpty)
            .keyboardShortcut(.defaultAction)
            Button("Relancer") { model.scan() }.buttonStyle(.peel)
        case .done:
            Button { model.scan() } label: { Label("Nouvelle analyse", systemImage: "arrow.clockwise") }
                .buttonStyle(.zest)
        }
    }

    private var lifetimeStats: some View {
        VStack(alignment: .trailing, spacing: 4) {
            Text("Pressé avec Lemon").font(.rounded(11, .semibold)).foregroundStyle(Citrus.inkSoft)
            Text(Fmt.bytes(settings.totalCleaned)).font(.rounded(24, .bold)).foregroundStyle(Citrus.leafDeep)
            if let last = settings.lastCleanDate {
                Text("Dernier nettoyage \(Fmt.relative(last))").font(.rounded(11)).foregroundStyle(Citrus.inkFaint)
            }
        }
    }

    // MARK: Analyse en direct

    private var scanningList: some View {
        Card {
            VStack(alignment: .leading, spacing: 12) {
                SectionLabel(text: "Déjà trouvé", trailing: Fmt.percent(model.fraction))
                JuiceBar(value: model.fraction, tint: Citrus.zest)
                ForEach(model.categories) { c in
                    HStack(spacing: 12) {
                        IconChip(symbol: c.symbol, tint: c.tint, size: 26)
                        Text(c.title).font(.rounded(13, .medium)).foregroundStyle(Citrus.ink)
                        Spacer()
                        Text(Fmt.bytes(model.size(of: c)))
                            .font(.rounded(13, .semibold)).monospacedDigit()
                            .foregroundStyle(Citrus.inkSoft)
                            .contentTransition(.numericText())
                    }
                    .transition(.move(edge: .top).combined(with: .opacity))
                }
            }
            .animation(.spring(response: 0.4), value: model.categories)
        }
    }
}

// MARK: - Aperçu des catégories

private struct CategoryOverview: View {
    private let columns = [GridItem(.adaptive(minimum: 250), spacing: 14)]

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionLabel(text: "Ce que Lemon inspecte")
            LazyVGrid(columns: columns, spacing: 14) {
                ForEach(CleanCategory.allCases) { c in
                    Card(padding: 14) {
                        HStack(alignment: .top, spacing: 12) {
                            IconChip(symbol: c.symbol, tint: c.tint)
                            VStack(alignment: .leading, spacing: 3) {
                                Text(c.title).font(.rounded(13, .semibold)).foregroundStyle(Citrus.ink)
                                Text(c.subtitle).font(.rounded(11.5)).foregroundStyle(Citrus.inkSoft)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                        }
                    }
                }
            }
        }
    }
}

// MARK: - Revue

private struct CleanReview: View {
    @Bindable var model: CleanModel

    var body: some View {
        HStack(alignment: .top, spacing: 16) {
            Card(padding: 8) {
                VStack(spacing: 2) {
                    ForEach(model.categories) { c in
                        CategoryRow(model: model, category: c)
                    }
                }
            }
            .frame(width: 320)

            Card(padding: 0) {
                if let c = model.focused ?? model.categories.first {
                    VStack(alignment: .leading, spacing: 0) {
                        HStack(alignment: .top) {
                            VStack(alignment: .leading, spacing: 3) {
                                Text(c.title).font(.rounded(17, .bold)).foregroundStyle(Citrus.ink)
                                Text(c.subtitle).font(.rounded(12)).foregroundStyle(Citrus.inkSoft)
                            }
                            Spacer()
                            Menu {
                                Button("Tout sélectionner") { model.selectAll() }
                                Button("Sélection recommandée") { model.restoreRecommended() }
                                Button("Tout désélectionner") { model.clearSelection() }
                            } label: {
                                Image(systemName: "checklist")
                            }
                            .menuStyle(.borderlessButton)
                            .fixedSize()
                            .help("Sélection")
                        }
                        .padding(16)
                        Divider().overlay(Citrus.line)
                        LazyVStack(spacing: 0) {
                            ForEach(model.items(in: c)) { item in
                                CleanItemRow(model: model, item: item)
                                Divider().overlay(Citrus.line).padding(.leading, 46)
                            }
                        }
                    }
                }
            }
        }
    }
}

private struct CategoryRow: View {
    @Bindable var model: CleanModel
    let category: CleanCategory

    var body: some View {
        let isFocused = (model.focused ?? model.categories.first) == category
        let list = model.items(in: category)
        HStack(spacing: 10) {
            LemonCheckbox(state: model.checkState(of: category)) { model.toggle(category) }
            Button { model.focused = category } label: {
                HStack(spacing: 10) {
                    IconChip(symbol: category.symbol, tint: category.tint, size: 28)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(category.title).font(.rounded(13, .semibold)).foregroundStyle(Citrus.ink)
                            .lineLimit(1).minimumScaleFactor(0.85)
                        Text("\(list.filter { model.selected.contains($0.id) }.count)/\(list.count) sélectionnés")
                            .font(.rounded(11)).foregroundStyle(Citrus.inkSoft)
                    }
                    Spacer(minLength: 4)
                    Text(Fmt.bytes(model.size(of: category)))
                        .font(.rounded(12.5, .semibold)).monospacedDigit()
                        .foregroundStyle(isFocused ? Citrus.ink : Citrus.inkSoft)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("\(category.title), \(Fmt.bytes(model.size(of: category)))")
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(isFocused ? Citrus.cardAlt : .clear))
    }
}

private struct CleanItemRow: View {
    @Bindable var model: CleanModel
    let item: CleanItem
    @Environment(LemonSettings.self) private var settings

    var body: some View {
        HStack(spacing: 12) {
            LemonCheckbox(state: model.selected.contains(item.id) ? .on : .off, disabled: item.blockedBy != nil) {
                model.toggle(item)
            }
            Button { model.toggle(item) } label: {
                HStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: 3) {
                        HStack(spacing: 6) {
                            Text(item.name).font(.rounded(13, .medium)).foregroundStyle(Citrus.ink).lineLimit(1)
                            if let app = item.blockedBy {
                                Pill(text: "\(app) est ouverte", tint: Citrus.orange, symbol: "app.badge")
                                    .help("Fermez l'application pour nettoyer cet élément")
                            } else if item.safety == .review {
                                Pill(text: "À vérifier", tint: Citrus.kumquat, symbol: "eye")
                                    .help("Non sélectionné d'office : peut contenir un état réutilisable.")
                            }
                        }
                        Text(item.detail).font(.rounded(11)).foregroundStyle(Citrus.inkFaint)
                            .lineLimit(1).truncationMode(.middle)
                    }
                    Spacer(minLength: 8)
                    Text(Fmt.bytes(item.size)).font(.rounded(12.5, .semibold)).monospacedDigit().foregroundStyle(Citrus.inkSoft)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            Menu {
                Button("Révéler dans le Finder") { FileRemover.reveal(item.paths[0]) }
                Button("Copier le chemin") { FileRemover.copyPath(item.paths.joined(separator: "\n")) }
                Divider()
                Button("Ne jamais nettoyer") { model.neverClean(item) }
            } label: {
                Image(systemName: "ellipsis").foregroundStyle(Citrus.inkFaint)
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .fixedSize()
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
    }
}

// MARK: - Résultat

struct CleanResultView: View {
    let result: CleanResult

    var body: some View {
        Card {
            VStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 14) {
                    IconChip(symbol: "checkmark.seal.fill", tint: Citrus.leaf, size: 42)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(result.freed > 0 ? "Fraîcheur retrouvée" : "Votre Mac était déjà frais")
                            .font(.rounded(17, .bold)).foregroundStyle(Citrus.ink)
                        Text(result.mode == .trash && result.freed > 0
                             ? "Les éléments sont dans la Corbeille. Videz-la pour récupérer l'espace."
                             : "L'espace est disponible immédiatement.")
                            .font(.rounded(12.5)).foregroundStyle(Citrus.inkSoft)
                    }
                }
                ForEach(SkipReason.allCases, id: \.self) { reason in
                    let paths = result.issues(for: reason)
                    if !paths.isEmpty {
                        DisclosureGroup {
                            VStack(alignment: .leading, spacing: 4) {
                                ForEach(paths.prefix(40), id: \.self) { p in
                                    HStack {
                                        Text(p.abbreviatingHome).font(.system(size: 11, design: .monospaced))
                                            .foregroundStyle(Citrus.inkSoft).lineLimit(1).truncationMode(.middle)
                                        Spacer()
                                        RoundIconButton(symbol: "magnifyingglass", help: "Révéler dans le Finder") {
                                            FileRemover.reveal(p)
                                        }
                                    }
                                }
                                if paths.count > 40 {
                                    Text("… et \(paths.count - 40) autres").font(.rounded(11)).foregroundStyle(Citrus.inkFaint)
                                }
                            }
                            .padding(.top, 6)
                        } label: {
                            HStack {
                                Text(reason.rawValue).font(.rounded(13, .semibold)).foregroundStyle(Citrus.ink)
                                Pill(text: "\(paths.count)", tint: reason == .failed ? Citrus.bloodOrange : Citrus.kumquat)
                            }
                        }
                    }
                }
                if result.issues.contains(where: { $0.reason == .permission }) && !Permissions.hasFullDiskAccess {
                    Button("Accorder l'accès complet au disque") { Permissions.openFullDiskAccessSettings() }
                        .buttonStyle(.zest(.secondary, compact: true))
                }
            }
        }
    }
}
