import SwiftUI

/// Nettoyer : accueil (`CleanHome`), puis analyse, revue et résultat — maquette « C · Résultats d'analyse ».
struct CleanView: View {
    @Bindable var model: CleanModel
    var analyze: AnalyzeModel
    @Environment(LemonSettings.self) private var settings

    var body: some View {
        if model.phase == .idle {
            CleanHome(model: model, analyze: analyze)
        } else {
            AgrumeScreen(scrolls: model.phase == .done) {
                ScreenHeader(eyebrow: eyebrow, title: headline, subtitle: subline,
                             alert: model.hasFullDiskAccess ? nil : "Accès disque limité · Activer",
                             alertAction: { Permissions.openFullDiskAccessSettings() }) {
                    actions
                }

                ProportionBar(segments: barSegments, height: 10)
                    .padding(.top, 26)

                Group {
                    switch model.phase {
                    case .idle: EmptyView()
                    case .scanning: ScanningList(model: model)
                    case .review: CleanReview(model: model)
                    case .cleaning: Spacer()
                    case .done: if let result = model.result { CleanResultView(result: result) }
                    }
                }
                .padding(.top, 26)
            }
        }
    }

    // MARK: En-tête

    private var eyebrow: String {
        switch model.phase {
        case .idle: ""
        case .scanning: "Analyse en cours · \(Fmt.percent(model.fraction))"
        case .review:
            "Analyse terminée · \(Fmt.plural(model.items.count, "élément")) dans \(Fmt.plural(model.categories.count, "catégorie"))"
        case .cleaning: "Pressage en cours · \(Fmt.percent(model.fraction))"
        case .done: "Nettoyage terminé"
        }
    }

    private var headline: String {
        switch model.phase {
        case .idle: ""
        case .scanning: model.totalFound > 0 ? "\(Fmt.bytes(model.totalFound)) trouvés." : "On cherche les pépins…"
        case .review: "\(Fmt.bytes(model.totalSelected)) prêts."
        case .cleaning: "On presse…"
        case .done:
            if let r = model.result, r.freed > 0 {
                r.mode == .trash ? "\(Fmt.bytes(r.freed)) à la Corbeille." : "\(Fmt.bytes(r.freed)) libérés."
            } else { "Rien à presser." }
        }
    }

    private var subline: String {
        switch model.phase {
        case .idle: ""
        case .scanning, .cleaning: model.status
        case .review:
            "Sur \(Fmt.bytes(model.totalFound)) trouvés. Le reste attend votre avis, rien ne part sans vous."
        case .done:
            model.result.map { r in
                let skipped = r.issues.count
                let base = Fmt.plural(r.cleanedItems, "élément nettoyé", "éléments nettoyés")
                let trash = r.mode == .trash && r.freed > 0 ? ". Videz la Corbeille pour récupérer l'espace." : "."
                return base + (skipped > 0 ? " · \(skipped) ignorés" : "") + trash
            } ?? ""
        }
    }

    private var barSegments: [ProportionSegment] {
        switch model.phase {
        case .review:
            [ProportionSegment(id: "sel", value: Double(model.totalSelected), color: Agrume.juice),
             ProportionSegment(id: "rest", value: Double(model.totalFound - model.totalSelected), color: Agrume.restTrack)]
        case .done:
            [ProportionSegment(id: "sel", value: 1, color: Agrume.juice)]
        default:
            [ProportionSegment(id: "sel", value: model.fraction, color: Agrume.juice),
             ProportionSegment(id: "rest", value: 1 - model.fraction, color: Agrume.restTrack)]
        }
    }

    @ViewBuilder private var actions: some View {
        switch model.phase {
        case .idle: EmptyView()
        case .scanning, .cleaning:
            Button("Annuler") { model.cancel() }.buttonStyle(.agrume(.secondary))
        case .review:
            Button("Relancer") { model.scan() }.buttonStyle(.agrume(.secondary))
            Button(settings.removalMode == .trash
                   ? "Mettre \(Fmt.bytes(model.totalSelected)) à la Corbeille"
                   : "Presser \(Fmt.bytes(model.totalSelected))") { model.clean() }
                .buttonStyle(.agrume(.primary))
                .disabled(model.selected.isEmpty)
                .keyboardShortcut(.defaultAction)
        case .done:
            Button("Nouvelle analyse") { model.scan() }
                .buttonStyle(.agrume(.primary))
                .keyboardShortcut(.defaultAction)
        }
    }
}

// MARK: - Analyse en direct

private struct ScanningList: View {
    var model: CleanModel

    var body: some View {
        ScrollView {
            VStack(spacing: 0) {
                ForEach(model.categories) { c in
                    HStack {
                        Text(c.title).font(.ui(14, .medium))
                        Spacer()
                        Text(Fmt.bytes(model.size(of: c)))
                            .font(.ui(14)).foregroundStyle(Agrume.inkSoft).monospacedDigit()
                            .contentTransition(.numericText())
                    }
                    .frame(height: 44)
                    .overlay(alignment: .top) { Hairline() }
                    .transition(.opacity)
                }
            }
            .frame(maxWidth: 520, alignment: .leading)
            .animation(.easeOut(duration: 0.3), value: model.categories)
        }
        .scrollContentBackground(.hidden)
    }
}

// MARK: - Revue

private struct CleanReview: View {
    @Bindable var model: CleanModel

    var body: some View {
        HStack(alignment: .top, spacing: 24) {
            ScrollView {
                VStack(spacing: 0) {
                    ForEach(model.categories) { c in
                        CategoryRow(model: model, category: c)
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .frame(width: 300)

            VStack(alignment: .leading, spacing: 0) {
                if let c = model.focused ?? model.categories.first {
                    HStack(alignment: .firstTextBaseline) {
                        Text(c.title).displayStyle(.section).accessibilityAddTraits(.isHeader)
                        Spacer()
                        Menu {
                            Button("Tout sélectionner") { model.selectAll() }
                            Button("Sélection recommandée") { model.restoreRecommended() }
                            Button("Tout désélectionner") { model.clearSelection() }
                        } label: {
                            Text("Sélection").font(.ui(13, .semibold)).foregroundStyle(Agrume.ink)
                        }
                        .menuStyle(.borderlessButton)
                        .fixedSize()
                    }
                    .padding(.top, 4)
                    Text(c.subtitle).font(.ui(13)).foregroundStyle(Agrume.inkMuted)
                        .padding(.top, 4).padding(.bottom, 12)
                    ScrollView {
                        LazyVStack(spacing: 0) {
                            ForEach(model.items(in: c)) { item in
                                CleanItemRow(model: model, item: item)
                            }
                        }
                    }
                    .scrollContentBackground(.hidden)
                }
            }
            .padding(.leading, 24)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .overlay(alignment: .leading) { Agrume.line.frame(width: 1) }
        }
        .frame(maxHeight: .infinity, alignment: .top)
    }
}

private struct CategoryRow: View {
    @Bindable var model: CleanModel
    let category: CleanCategory
    @State private var hovering = false

    var body: some View {
        let isFocused = (model.focused ?? model.categories.first) == category
        let list = model.items(in: category)
        let chosen = list.filter { model.selected.contains($0.id) }.count
        Button { model.focused = category } label: {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 0) {
                    Text(category.title).font(.ui(14, isFocused ? .semibold : .medium)).foregroundStyle(Agrume.ink)
                        .lineLimit(1)
                    Text(chosen == 0 ? "aucun sélectionné" : "\(chosen) sur \(list.count)")
                        .font(.ui(12)).foregroundStyle(isFocused ? Agrume.inkSoft : Agrume.inkMuted)
                }
                Spacer(minLength: 4)
                Text(Fmt.bytes(model.size(of: category)))
                    .font(.ui(14, isFocused ? .semibold : .regular)).monospacedDigit()
                    .foregroundStyle(isFocused ? Agrume.ink : Agrume.inkSoft)
            }
            .padding(.horizontal, 14)
            .frame(height: 50)
            .background(RoundedRectangle(cornerRadius: Agrume.Radius.field, style: .continuous)
                .fill(isFocused ? Agrume.pulp : (hovering ? Agrume.pulpSoft : .clear)))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .contextMenu {
            Button(model.checkState(of: category) == .on ? "Tout décocher dans cette catégorie" : "Tout cocher dans cette catégorie") {
                model.toggle(category)
            }
        }
        .accessibilityLabel("\(category.title), \(Fmt.bytes(model.size(of: category))), \(chosen) sur \(list.count) sélectionnés")
        .accessibilityAddTraits(isFocused ? .isSelected : [])
    }
}

private struct CleanItemRow: View {
    @Bindable var model: CleanModel
    let item: CleanItem

    var body: some View {
        HStack(spacing: 12) {
            AgrumeCheckbox(state: model.selected.contains(item.id) ? .on : .off,
                           disabled: item.blockedBy != nil, label: item.name) {
                model.toggle(item)
            }
            Button { model.toggle(item) } label: {
                HStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 6) {
                            Text(item.name).font(.ui(14, .medium)).foregroundStyle(Agrume.ink).lineLimit(1)
                            if let app = item.blockedBy {
                                Tag(text: "\(app) est ouverte")
                                    .help("Fermez l'application pour nettoyer cet élément")
                            } else if item.safety == .review {
                                Tag(text: "À vérifier")
                                    .help("Non sélectionné d'office : peut contenir un état réutilisable.")
                            }
                        }
                        Text(item.detail).font(.ui(12)).foregroundStyle(Agrume.inkMuted)
                            .lineLimit(1).truncationMode(.middle)
                    }
                    Spacer(minLength: 8)
                    Text(Fmt.bytes(item.size)).font(.ui(14, .semibold)).monospacedDigit().foregroundStyle(Agrume.ink)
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
                Image(systemName: "ellipsis").foregroundStyle(Agrume.inkFaint)
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .fixedSize()
            .accessibilityLabel("Plus d'actions")
        }
        .padding(.vertical, 11)
        .overlay(alignment: .top) { Hairline() }
    }
}

// MARK: - Résultat

struct CleanResultView: View {
    let result: CleanResult

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if result.issues.isEmpty {
                Text(result.freed > 0 ? "Fraîcheur retrouvée. Tout s'est bien passé." : "Votre Mac était déjà frais.")
                    .font(.ui(15)).foregroundStyle(Agrume.leaf).fontWeight(.semibold)
            } else {
                SectionTitle("Ce qui a été laissé de côté")
                ForEach(SkipReason.allCases, id: \.self) { reason in
                    let paths = result.issues(for: reason)
                    if !paths.isEmpty {
                        DisclosureGroup {
                            VStack(alignment: .leading, spacing: 4) {
                                ForEach(paths.prefix(40), id: \.self) { p in
                                    HStack {
                                        Text(p.abbreviatingHome).font(.system(size: 12, design: .monospaced))
                                            .foregroundStyle(Agrume.inkMuted).lineLimit(1).truncationMode(.middle)
                                        Spacer()
                                        Button("Révéler") { FileRemover.reveal(p) }
                                            .buttonStyle(.plain).font(.ui(12, .semibold))
                                    }
                                }
                                if paths.count > 40 {
                                    Text("… et \(paths.count - 40) autres").font(.ui(12)).foregroundStyle(Agrume.inkMuted)
                                }
                            }
                            .padding(.vertical, 6)
                        } label: {
                            HStack(spacing: 8) {
                                Text(reason.rawValue).font(.ui(14, .medium)).foregroundStyle(Agrume.ink)
                                Tag(text: "\(paths.count)", tone: reason == .failed ? .danger : .amber)
                            }
                        }
                        .padding(.vertical, 10)
                        .overlay(alignment: .top) { Hairline() }
                    }
                }
                if result.issues.contains(where: { $0.reason == .permission }) && !Permissions.hasFullDiskAccess {
                    Button("Accorder l'accès complet au disque") { Permissions.openFullDiskAccessSettings() }
                        .buttonStyle(.agrume(.tonal, .mini))
                        .padding(.top, 14)
                }
            }
        }
        .frame(maxWidth: 720, alignment: .leading)
    }
}
