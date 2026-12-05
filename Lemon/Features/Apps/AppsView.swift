import SwiftUI

/// Applications — non maquetté : même système que les écrans « C · … ».
struct AppsView: View {
    @Bindable var model: AppsModel

    var body: some View {
        AgrumeScreen {
            ScreenHeader(eyebrow: "Applications · \(model.segment.rawValue)", title: headline, subtitle: subline) {
                actions
            }

            SegmentTabs(selection: $model.segment, options: AppsModel.Segment.allCases.map { ($0, $0.rawValue) })
                .padding(.top, 24)

            Group {
                switch model.segment {
                case .uninstall: UninstallList(model: model)
                case .startup: StartupList(model: model)
                case .orphans: OrphanList(model: model)
                }
            }
            .padding(.top, 18)
        }
        .overlay(alignment: .bottom) {
            if let toast = model.toast {
                Text(toast)
                    .font(.ui(13, .semibold))
                    .foregroundStyle(Agrume.primaryLabel)
                    .padding(.horizontal, 18)
                    .frame(height: 40)
                    .background(Capsule().fill(Agrume.primaryFill))
                    .padding(.bottom, 24)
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

    private var headline: String {
        switch model.segment {
        case .uninstall:
            model.loadingApps ? "Inventaire du verger…" : "\(Fmt.plural(model.apps.count, "app")), \(Fmt.bytes(model.totalAppsSize))."
        case .startup:
            model.loadingStartup ? "On regarde au démarrage…" : "\(Fmt.plural(model.startupItems.count, "agent")) au démarrage."
        case .orphans:
            model.loadingOrphans ? "On cherche les restes…"
                : (model.orphans.isEmpty ? "Aucun reste." : "\(Fmt.bytes(model.orphans.reduce(0) { $0 + $1.size })) de restes.")
        }
    }

    private var subline: String {
        switch model.segment {
        case .uninstall: "Désinstallez proprement : l'app, ses préférences, caches, conteneurs et agents de démarrage."
        case .startup: "Les éléments marqués « Cassé » pointent vers un programme qui n'existe plus."
        case .orphans: "Données d'apps déjà supprimées. Certaines appartiennent à des outils sans app visible : vérifiez."
        }
    }

    @ViewBuilder private var actions: some View {
        switch model.segment {
        case .uninstall:
            Button("Actualiser") { model.loadApps() }.buttonStyle(.agrume(.secondary))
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
            .buttonStyle(.agrume(.primary))
            .disabled(model.selectedApps.isEmpty || model.preparingPlan || model.working)
        case .startup:
            Button("Éléments de connexion…") { Permissions.openLoginItemsSettings() }.buttonStyle(.agrume(.secondary))
            Button("Actualiser") { model.loadStartup() }.buttonStyle(.agrume(.secondary))
        case .orphans:
            Button("Actualiser") { model.loadOrphans() }.buttonStyle(.agrume(.secondary))
            Button(model.selectedOrphans.isEmpty ? "Mettre à la Corbeille"
                   : "Mettre \(Fmt.bytes(model.orphans.filter { model.selectedOrphans.contains($0.id) }.reduce(0) { $0 + $1.size })) à la Corbeille") {
                model.removeOrphans()
            }
            .buttonStyle(.agrume(.primary))
            .disabled(model.selectedOrphans.isEmpty)
        }
    }
}

// MARK: - Désinstaller

private struct UninstallList: View {
    @Bindable var model: AppsModel

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 12) {
                TextField("Rechercher une app", text: $model.search)
                    .textFieldStyle(.roundedBorder)
                    .frame(maxWidth: 260)
                Picker("Trier par", selection: $model.sort) {
                    ForEach(AppsModel.Sort.allCases) { Text($0.rawValue).tag($0) }
                }
                .font(.ui(13))
                .frame(width: 230)
            }
            .padding(.bottom, 12)

            if model.loadingApps {
                ProgressView().controlSize(.small).padding(.vertical, 30)
            } else if model.visibleApps.isEmpty {
                Text("Aucune application ne correspond à la recherche.")
                    .font(.ui(14)).foregroundStyle(Agrume.inkSoft).padding(.vertical, 30)
            }
            LazyVStack(spacing: 0) {
                ForEach(model.visibleApps) { app in
                    AppRow(model: model, app: app)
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
            AgrumeCheckbox(state: model.selectedApps.contains(app.id) ? .on : .off, disabled: app.isProtected, label: app.name) {
                model.toggle(app)
            }
            Image(nsImage: NSWorkspace.shared.icon(forFile: app.path)).resizable().frame(width: 30, height: 30)
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(app.name).font(.ui(14, .medium)).foregroundStyle(Agrume.ink).lineLimit(1)
                    Tag(text: app.source.rawValue, tone: .neutral)
                    if app.isProtected { Tag(text: "Système", tone: .neutral) }
                }
                Text([app.version.map { "v\($0)" }, app.lastUsed.map { "utilisée \(Fmt.relative($0))" } ?? "jamais ouverte"]
                        .compactMap { $0 }.joined(separator: " · "))
                    .font(.ui(12)).foregroundStyle(Agrume.inkMuted)
            }
            Spacer()
            if let size = app.size {
                Text(Fmt.bytes(size)).font(.ui(14, .semibold)).monospacedDigit().foregroundStyle(Agrume.ink)
            } else {
                ProgressView().controlSize(.mini)
            }
        }
        .padding(.vertical, 9)
        .overlay(alignment: .top) { Hairline() }
        .contentShape(Rectangle())
        .onTapGesture { model.toggle(app) }
        .contextMenu {
            Button("Révéler dans le Finder") { FileRemover.reveal(app.path) }
            if let id = app.bundleID { Button("Copier l'identifiant") { FileRemover.copyPath(id) } }
        }
    }
}

private struct UninstallSheet: View {
    @Bindable var model: AppsModel
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 6) {
                Text("Désinstaller \(Fmt.plural(model.plan.count, "application")).").displayStyle(.block)
                Text("Total : \(Fmt.bytes(model.plan.reduce(0) { $0 + $1.total })). Les éléments de votre session vont dans la Corbeille ; les éléments système sont supprimés avec votre mot de passe.")
                    .font(.ui(13)).foregroundStyle(Agrume.inkSoft)
                    .fixedSize(horizontal: false, vertical: true)
            }
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    ForEach($model.plan) { $p in
                        VStack(alignment: .leading, spacing: 0) {
                            HStack(spacing: 10) {
                                Image(nsImage: NSWorkspace.shared.icon(forFile: p.app.path)).resizable().frame(width: 26, height: 26)
                                Text(p.app.name).font(.ui(15, .semibold))
                                if NSRunningApplication.runningApplications(withBundleIdentifier: p.app.bundleID ?? "-").isEmpty == false {
                                    Tag(text: "Sera fermée")
                                }
                                Spacer()
                                Text(Fmt.bytes(p.total)).font(.ui(14, .semibold)).monospacedDigit()
                            }
                            .padding(.bottom, 8)
                            if p.remnants.isEmpty {
                                Text("Aucun reste trouvé.").font(.ui(12)).foregroundStyle(Agrume.inkMuted).padding(.leading, 36)
                            }
                            ForEach(p.remnants) { r in
                                HStack(spacing: 10) {
                                    AgrumeCheckbox(state: p.selectedRemnants.contains(r.id) ? .on : .off, size: 16, label: r.kind) {
                                        if p.selectedRemnants.contains(r.id) { p.selectedRemnants.remove(r.id) } else { p.selectedRemnants.insert(r.id) }
                                    }
                                    VStack(alignment: .leading, spacing: 1) {
                                        Text(r.kind).font(.ui(13, .medium))
                                        Text(r.path.abbreviatingHome).font(.ui(11)).foregroundStyle(Agrume.inkMuted)
                                            .lineLimit(1).truncationMode(.middle)
                                    }
                                    if r.needsAdmin {
                                        Image(systemName: "lock").font(.system(size: 11)).foregroundStyle(Agrume.inkFaint)
                                            .accessibilityLabel("Mot de passe requis")
                                    }
                                    Spacer()
                                    Text(Fmt.bytes(r.size)).font(.ui(12)).monospacedDigit().foregroundStyle(Agrume.inkSoft)
                                }
                                .padding(.vertical, 7)
                                .padding(.leading, 36)
                                .overlay(alignment: .top) { Hairline().padding(.leading, 36) }
                            }
                        }
                    }
                }
            }
            .frame(maxHeight: 420)
            HStack(spacing: 10) {
                Spacer()
                Button("Annuler") { dismiss() }.buttonStyle(.agrume(.secondary, .small)).keyboardShortcut(.cancelAction)
                Button("Désinstaller") { model.runUninstall() }.buttonStyle(.agrume(.danger, .small)).keyboardShortcut(.defaultAction)
            }
        }
        .padding(28)
        .frame(width: 620)
        .background(Agrume.paper)
        .foregroundStyle(Agrume.ink)
    }
}

// MARK: - Démarrage

private struct StartupList: View {
    @Bindable var model: AppsModel
    @State private var pendingRemoval: StartupItem?

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if model.loadingStartup {
                ProgressView().controlSize(.small).padding(.vertical, 30)
            } else if model.startupItems.isEmpty {
                Text("Aucun agent tiers ne se lance avec votre Mac.")
                    .font(.ui(14)).foregroundStyle(Agrume.inkSoft).padding(.vertical, 30)
            }
            LazyVStack(spacing: 0) {
                ForEach(model.startupItems) { item in
                    HStack(spacing: 12) {
                        VStack(alignment: .leading, spacing: 2) {
                            HStack(spacing: 6) {
                                Text(item.displayName).font(.ui(14, .medium)).lineLimit(1)
                                if item.programMissing { Tag(text: "Cassé", tone: .danger) }
                                if item.isLoaded == true { Tag(text: "Actif", tone: .leaf) }
                                if item.keepAlive { Tag(text: "Toujours relancé") }
                            }
                            Text("\(item.scope.rawValue) · \(item.label)").font(.ui(12)).foregroundStyle(Agrume.inkMuted).lineLimit(1)
                        }
                        Spacer()
                        Button("Révéler") { FileRemover.reveal(item.path) }.buttonStyle(.agrume(.link))
                        Button("Retirer") { pendingRemoval = item }.buttonStyle(.agrume(.secondary, .mini))
                    }
                    .padding(.vertical, 10)
                    .overlay(alignment: .top) { Hairline() }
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
        VStack(alignment: .leading, spacing: 0) {
            if model.loadingOrphans {
                ProgressView().controlSize(.small).padding(.vertical, 30)
            } else if model.orphans.isEmpty {
                Text("Toutes les données trouvées appartiennent à des apps installées.")
                    .font(.ui(14)).foregroundStyle(Agrume.inkSoft).padding(.vertical, 30)
            }
            LazyVStack(spacing: 0) {
                ForEach(model.orphans) { r in
                    HStack(spacing: 12) {
                        AgrumeCheckbox(state: model.selectedOrphans.contains(r.id) ? .on : .off,
                                       label: (r.path as NSString).lastPathComponent) {
                            if model.selectedOrphans.contains(r.id) { model.selectedOrphans.remove(r.id) } else { model.selectedOrphans.insert(r.id) }
                        }
                        VStack(alignment: .leading, spacing: 2) {
                            Text((r.path as NSString).lastPathComponent).font(.ui(14, .medium)).lineLimit(1)
                            Text("\(r.kind) · \(r.path.abbreviatingHome)").font(.ui(12)).foregroundStyle(Agrume.inkMuted)
                                .lineLimit(1).truncationMode(.middle)
                        }
                        Spacer()
                        Button("Révéler") { FileRemover.reveal(r.path) }.buttonStyle(.agrume(.link))
                        Text(Fmt.bytes(r.size)).font(.ui(14, .semibold)).monospacedDigit()
                    }
                    .padding(.vertical, 10)
                    .overlay(alignment: .top) { Hairline() }
                }
            }
        }
    }
}
