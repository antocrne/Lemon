import SwiftUI

struct AppsView: View {
    @Bindable var model: AppsModel

    var body: some View {
        ScreenScroll {
            hero
            Picker("", selection: $model.segment) {
                ForEach(AppsModel.Segment.allCases) { Text($0.rawValue).tag($0) }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .frame(maxWidth: 480)

            switch model.segment {
            case .uninstall: UninstallList(model: model)
            case .startup: StartupList(model: model)
            case .orphans: OrphanList(model: model)
            }
        }
        .overlay(alignment: .bottom) {
            if let toast = model.toast {
                Text(toast)
                    .font(.rounded(13, .semibold))
                    .foregroundStyle(Citrus.onLemon)
                    .padding(.horizontal, 18).padding(.vertical, 10)
                    .background(Capsule().fill(Citrus.lemon).shadow(color: .black.opacity(0.15), radius: 10, y: 4))
                    .padding(.bottom, 20)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .sheet(isPresented: $model.showPlan) { UninstallSheet(model: model) }
        .onAppear { model.loadIfNeeded() }
        .onChange(of: model.segment) { _, s in
            if s == .startup && model.startupItems.isEmpty { model.loadStartup() }
            if s == .orphans && model.orphans.isEmpty && !model.loadingOrphans { model.loadOrphans() }
        }
    }

    private var hero: some View {
        HeroPanel {
            HStack(spacing: 24) {
                ZStack {
                    SliceGauge(progress: 1, tint: Citrus.orange).frame(width: 110, height: 110)
                    Image(systemName: "square.grid.2x2.fill").font(.system(size: 22, weight: .bold))
                        .foregroundStyle(Citrus.onLemon.opacity(0.75))
                        .padding(8).background(Circle().fill(Citrus.pith))
                }
                VStack(alignment: .leading, spacing: 6) {
                    Text("APPLICATIONS").font(.rounded(12, .bold)).tracking(1).foregroundStyle(Citrus.leafDeep)
                    Text(model.loadingApps ? "Inventaire du verger…" : "\(Fmt.plural(model.apps.count, "app")) · \(Fmt.bytes(model.totalAppsSize))")
                        .font(.rounded(28, .bold)).foregroundStyle(Citrus.ink)
                    Text("Désinstallez proprement : l'app, ses préférences, caches, conteneurs et agents de démarrage.")
                        .font(.rounded(14)).foregroundStyle(Citrus.inkSoft)
                }
                Spacer()
            }
        }
    }
}

// MARK: - Désinstaller

private struct UninstallList: View {
    @Bindable var model: AppsModel

    var body: some View {
        Card(padding: 0) {
            VStack(spacing: 0) {
                HStack(spacing: 10) {
                    TextField("Rechercher une app", text: $model.search).textFieldStyle(.roundedBorder).frame(maxWidth: 260)
                    Picker("Trier par", selection: $model.sort) {
                        ForEach(AppsModel.Sort.allCases) { Text($0.rawValue).tag($0) }
                    }
                    .frame(width: 230)
                    Spacer()
                    Button { model.loadApps() } label: { Image(systemName: "arrow.clockwise") }
                        .buttonStyle(.zest(.secondary, compact: true)).help("Actualiser")
                    Button {
                        model.prepareUninstall()
                    } label: {
                        if model.preparingPlan || model.working {
                            ProgressView().controlSize(.small)
                        } else {
                            Text(model.selectedApps.isEmpty ? "Désinstaller"
                                 : "Désinstaller \(model.selectedApps.count) · \(Fmt.bytes(model.selectedAppsSize))")
                        }
                    }
                    .buttonStyle(.zest(.primary, compact: true))
                    .disabled(model.selectedApps.isEmpty || model.preparingPlan || model.working)
                }
                .padding(14)
                Divider().overlay(Citrus.line)
                if model.loadingApps {
                    ProgressView().padding(40)
                } else if model.visibleApps.isEmpty {
                    EmptyState(symbol: "magnifyingglass", title: "Aucune app", message: "Aucune application ne correspond à la recherche.")
                }
                LazyVStack(spacing: 0) {
                    ForEach(model.visibleApps) { app in
                        AppRow(model: model, app: app)
                        Divider().overlay(Citrus.line).padding(.leading, 84)
                    }
                }
            }
        }
    }
}

private struct AppRow: View {
    @Bindable var model: AppsModel
    let app: InstalledApp

    var body: some View {
        HStack(spacing: 12) {
            LemonCheckbox(state: model.selectedApps.contains(app.id) ? .on : .off, disabled: app.isProtected) { model.toggle(app) }
            Image(nsImage: NSWorkspace.shared.icon(forFile: app.path)).resizable().frame(width: 34, height: 34)
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(app.name).font(.rounded(13.5, .semibold)).foregroundStyle(Citrus.ink).lineLimit(1)
                    Pill(text: app.source.rawValue, tint: sourceTint)
                    if app.isProtected { Pill(text: "Système", tint: Citrus.sand, symbol: "lock.fill") }
                }
                Text([app.version.map { "v\($0)" }, app.lastUsed.map { "utilisée \(Fmt.relative($0))" } ?? "jamais ouverte"]
                        .compactMap { $0 }.joined(separator: " · "))
                    .font(.rounded(11.5)).foregroundStyle(Citrus.inkFaint)
            }
            Spacer()
            if let size = app.size {
                Text(Fmt.bytes(size)).font(.rounded(13, .semibold)).monospacedDigit().foregroundStyle(Citrus.inkSoft)
            } else {
                ProgressView().controlSize(.mini)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 9)
        .contentShape(Rectangle())
        .onTapGesture { model.toggle(app) }
        .contextMenu {
            Button("Révéler dans le Finder") { FileRemover.reveal(app.path) }
            if let id = app.bundleID { Button("Copier l'identifiant") { FileRemover.copyPath(id) } }
        }
    }

    private var sourceTint: Color {
        switch app.source {
        case .appStore: Citrus.sky
        case .homebrew: Citrus.orange
        case .apple: Citrus.sand
        case .web: Citrus.leaf
        }
    }
}

private struct UninstallSheet: View {
    @Bindable var model: AppsModel
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 12) {
                IconChip(symbol: "trash", tint: Citrus.bloodOrange, size: 38)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Désinstaller \(Fmt.plural(model.plan.count, "application"))").font(.rounded(19, .bold))
                    Text("Total : \(Fmt.bytes(model.plan.reduce(0) { $0 + $1.total })). Les éléments de votre session vont dans la Corbeille ; les éléments système sont supprimés avec votre mot de passe.")
                        .font(.rounded(12)).foregroundStyle(Citrus.inkSoft)
                }
            }
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    ForEach($model.plan) { $p in
                        VStack(alignment: .leading, spacing: 8) {
                            HStack(spacing: 10) {
                                Image(nsImage: NSWorkspace.shared.icon(forFile: p.app.path)).resizable().frame(width: 28, height: 28)
                                Text(p.app.name).font(.rounded(14, .semibold))
                                if NSRunningApplication.runningApplications(withBundleIdentifier: p.app.bundleID ?? "-").isEmpty == false {
                                    Pill(text: "Sera fermée", tint: Citrus.orange, symbol: "app.badge")
                                }
                                Spacer()
                                Text(Fmt.bytes(p.total)).font(.rounded(13, .semibold)).monospacedDigit()
                            }
                            if p.remnants.isEmpty {
                                Text("Aucun reste trouvé.").font(.rounded(12)).foregroundStyle(Citrus.inkFaint).padding(.leading, 38)
                            }
                            ForEach(p.remnants) { r in
                                HStack(spacing: 10) {
                                    LemonCheckbox(state: p.selectedRemnants.contains(r.id) ? .on : .off) {
                                        if p.selectedRemnants.contains(r.id) { p.selectedRemnants.remove(r.id) } else { p.selectedRemnants.insert(r.id) }
                                    }
                                    VStack(alignment: .leading, spacing: 1) {
                                        Text(r.kind).font(.rounded(12, .medium))
                                        Text(r.path.abbreviatingHome).font(.system(size: 10.5, design: .monospaced))
                                            .foregroundStyle(Citrus.inkFaint).lineLimit(1).truncationMode(.middle)
                                    }
                                    if r.needsAdmin { Image(systemName: "lock.fill").font(.caption2).foregroundStyle(Citrus.inkFaint) }
                                    Spacer()
                                    Text(Fmt.bytes(r.size)).font(.rounded(11.5)).monospacedDigit().foregroundStyle(Citrus.inkSoft)
                                }
                                .padding(.leading, 38)
                            }
                        }
                        .padding(12)
                        .background(RoundedRectangle(cornerRadius: 14).fill(Citrus.card))
                    }
                }
            }
            .frame(maxHeight: 420)
            HStack {
                Spacer()
                Button("Annuler") { dismiss() }.buttonStyle(.peel).keyboardShortcut(.cancelAction)
                Button("Désinstaller") { model.runUninstall() }.buttonStyle(.zest(.danger)).keyboardShortcut(.defaultAction)
            }
        }
        .padding(24)
        .frame(width: 620)
        .background(Citrus.canvas)
    }
}

// MARK: - Démarrage

private struct StartupList: View {
    @Bindable var model: AppsModel
    @State private var pendingRemoval: StartupItem?

    var body: some View {
        Card(padding: 0) {
            VStack(spacing: 0) {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Agents et services lancés automatiquement").font(.rounded(14, .semibold))
                        Text("Les éléments marqués « cassé » pointent vers un programme qui n'existe plus.")
                            .font(.rounded(12)).foregroundStyle(Citrus.inkSoft)
                    }
                    Spacer()
                    Button("Éléments de connexion…") { Permissions.openLoginItemsSettings() }
                        .buttonStyle(.zest(.secondary, compact: true))
                    Button { model.loadStartup() } label: { Image(systemName: "arrow.clockwise") }
                        .buttonStyle(.zest(.secondary, compact: true))
                }
                .padding(14)
                Divider().overlay(Citrus.line)
                if model.loadingStartup { ProgressView().padding(40) }
                else if model.startupItems.isEmpty {
                    EmptyState(symbol: "checkmark.circle", title: "Rien au démarrage", message: "Aucun agent tiers ne se lance avec votre Mac.")
                }
                LazyVStack(spacing: 0) {
                    ForEach(model.startupItems) { item in
                        HStack(spacing: 12) {
                            IconChip(symbol: item.scope == .user ? "person" : (item.scope == .system ? "gearshape.2" : "person.2"),
                                     tint: item.programMissing ? Citrus.bloodOrange : Citrus.bergamot, size: 30)
                            VStack(alignment: .leading, spacing: 2) {
                                HStack(spacing: 6) {
                                    Text(item.displayName).font(.rounded(13.5, .semibold)).lineLimit(1)
                                    if item.programMissing { Pill(text: "Cassé", tint: Citrus.bloodOrange, symbol: "bandage") }
                                    if item.isLoaded == true { Pill(text: "Actif", tint: Citrus.leaf) }
                                    if item.keepAlive { Pill(text: "Toujours relancé", tint: Citrus.kumquat) }
                                }
                                Text("\(item.scope.rawValue) · \(item.label)").font(.rounded(11)).foregroundStyle(Citrus.inkFaint).lineLimit(1)
                            }
                            Spacer()
                            RoundIconButton(symbol: "magnifyingglass", help: "Révéler le fichier") { FileRemover.reveal(item.path) }
                            Button("Retirer") { pendingRemoval = item }.buttonStyle(.zest(.secondary, compact: true))
                        }
                        .padding(.horizontal, 16).padding(.vertical, 10)
                        Divider().overlay(Citrus.line).padding(.leading, 58)
                    }
                }
            }
        }
        .confirmationDialog("Retirer « \(pendingRemoval?.displayName ?? "") » du démarrage ?",
                            isPresented: Binding(get: { pendingRemoval != nil }, set: { if !$0 { pendingRemoval = nil } }),
                            titleVisibility: .visible) {
            Button("Retirer", role: .destructive) {
                if let item = pendingRemoval { model.removeStartup(item) }
                pendingRemoval = nil
            }
        } message: {
            Text(pendingRemoval?.scope == .user
                 ? "Le service est arrêté et son fichier part à la Corbeille. L'app concernée peut cesser de fonctionner correctement."
                 : "Élément système : il sera supprimé définitivement avec votre mot de passe. L'app concernée peut cesser de fonctionner correctement.")
        }
    }
}

// MARK: - Restes orphelins

private struct OrphanList: View {
    @Bindable var model: AppsModel

    var body: some View {
        Card(padding: 0) {
            VStack(spacing: 0) {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Restes d'apps déjà supprimées").font(.rounded(14, .semibold))
                        Text("À vérifier : certains éléments appartiennent parfois à des outils sans app visible.")
                            .font(.rounded(12)).foregroundStyle(Citrus.inkSoft)
                    }
                    Spacer()
                    Button { model.loadOrphans() } label: { Image(systemName: "arrow.clockwise") }
                        .buttonStyle(.zest(.secondary, compact: true))
                    Button(model.selectedOrphans.isEmpty ? "Mettre à la Corbeille"
                           : "Mettre à la Corbeille · \(Fmt.bytes(model.orphans.filter { model.selectedOrphans.contains($0.id) }.reduce(0) { $0 + $1.size }))") {
                        model.removeOrphans()
                    }
                    .buttonStyle(.zest(.primary, compact: true))
                    .disabled(model.selectedOrphans.isEmpty)
                }
                .padding(14)
                Divider().overlay(Citrus.line)
                if model.loadingOrphans { ProgressView().padding(40) }
                else if model.orphans.isEmpty {
                    EmptyState(symbol: "leaf", title: "Aucun reste", message: "Toutes les données trouvées appartiennent à des apps installées.")
                }
                LazyVStack(spacing: 0) {
                    ForEach(model.orphans) { r in
                        HStack(spacing: 12) {
                            LemonCheckbox(state: model.selectedOrphans.contains(r.id) ? .on : .off) {
                                if model.selectedOrphans.contains(r.id) { model.selectedOrphans.remove(r.id) } else { model.selectedOrphans.insert(r.id) }
                            }
                            VStack(alignment: .leading, spacing: 2) {
                                Text((r.path as NSString).lastPathComponent).font(.rounded(13, .medium)).lineLimit(1)
                                Text("\(r.kind) · \(r.path.abbreviatingHome)").font(.rounded(11)).foregroundStyle(Citrus.inkFaint)
                                    .lineLimit(1).truncationMode(.middle)
                            }
                            Spacer()
                            RoundIconButton(symbol: "magnifyingglass", help: "Révéler dans le Finder") { FileRemover.reveal(r.path) }
                            Text(Fmt.bytes(r.size)).font(.rounded(12.5, .semibold)).monospacedDigit().foregroundStyle(Citrus.inkSoft)
                        }
                        .padding(.horizontal, 16).padding(.vertical, 9)
                        Divider().overlay(Citrus.line).padding(.leading, 46)
                    }
                }
            }
        }
    }
}
