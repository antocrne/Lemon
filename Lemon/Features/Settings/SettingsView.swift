import SwiftUI

struct SettingsView: View {
    @Environment(LemonSettings.self) private var settings

    var body: some View {
        TabView {
            GeneralSettings().tabItem { Label("Général", systemImage: "gearshape") }
            AppearanceSettings().tabItem { Label("Apparence", systemImage: "paintpalette") }
            CleaningSettings().tabItem { Label("Nettoyage", systemImage: "sparkles") }
            PermissionSettings().tabItem { Label("Permissions", systemImage: "lock.shield") }
        }
        .frame(width: 540, height: 460)
    }
}

private struct GeneralSettings: View {
    @Environment(LemonSettings.self) private var settings
    @State private var launchAtLogin = LemonSettings.shared.launchAtLogin

    var body: some View {
        @Bindable var settings = settings
        Form {
            Section("Application") {
                Toggle("Ouvrir Lemon à la connexion", isOn: $launchAtLogin)
                    .onChange(of: launchAtLogin) { _, v in settings.launchAtLogin = v }
            }
            Section("Barre des menus") {
                Toggle("Afficher Lemon dans la barre des menus", isOn: $settings.showMenuBar)
                Toggle("Afficher le pourcentage du processeur", isOn: $settings.menuBarShowsCPU)
                    .disabled(!settings.showMenuBar)
                Toggle("Afficher la température du processeur", isOn: $settings.menuBarShowsTemperature)
                    .disabled(!settings.showMenuBar)
            }
            Section("Outils rapides") {
                Picker("Durée d'essuyage de l'écran", selection: $settings.cleanScreenSeconds) {
                    Text("1 min").tag(60)
                    Text("2 min").tag(120)
                    Text("5 min").tag(300)
                }
            }
        }
        .formStyle(.grouped)
    }
}

private struct AppearanceSettings: View {
    @Environment(LemonSettings.self) private var settings
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        @Bindable var settings = settings
        Form {
            Section {
                HStack(spacing: 14) {
                    ForEach(WindowStyle.allCases) { style in
                        ChoiceTile(title: style.title, isSelected: settings.windowStyle == style) {
                            WindowPreview(style: style)
                        } action: {
                            select(style)
                        }
                    }
                }
                .frame(maxWidth: .infinity)
                Text(settings.windowStyle == .citron
                     ? "Lemon tient dans une tranche ronde : les quartiers choisissent l'écran, le cœur l'affiche. Glissez l'écorce pour la déplacer, clic droit pour revenir à la fenêtre classique."
                     : "La fenêtre rectangulaire avec la barre latérale.")
                    .font(.callout).foregroundStyle(.secondary)
            } header: { Text("Fenêtre") }

            Section {
                HStack(spacing: 14) {
                    ForEach(DockIconStyle.allCases) { style in
                        ChoiceTile(title: style.title, isSelected: settings.dockIcon == style) {
                            Image(nsImage: DockIcon.image(style, size: 128))
                                .resizable()
                                .frame(width: 64, height: 64)
                        } action: {
                            settings.dockIcon = style
                        }
                    }
                }
                .frame(maxWidth: .infinity)
                Text("S'applique au Dock pendant que Lemon est ouvert. Le Finder garde l'icône d'origine.")
                    .font(.callout).foregroundStyle(.secondary)
            } header: { Text("Icône du Dock") }
        }
        .formStyle(.grouped)
    }

    private func select(_ style: WindowStyle) {
        guard settings.windowStyle != style else { return }
        settings.windowStyle = style
        switch style {
        case .citron:
            CitronWindowController.closeClassicWindows()
            CitronWindowController.shared.show()
        case .classic:
            CitronWindowController.shared.close()
            openWindow(id: "main")
        }
    }
}

/// Vignette sélectionnable : aperçu, libellé, anneau jus quand elle est choisie.
private struct ChoiceTile<Preview: View>: View {
    let title: String
    let isSelected: Bool
    @ViewBuilder let preview: () -> Preview
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 6) {
                preview()
                    .frame(width: 76, height: 70)
                    .background(RoundedRectangle(cornerRadius: Agrume.Radius.field, style: .continuous)
                        .fill(isSelected ? Agrume.pulp : Color.clear))
                    .overlay(RoundedRectangle(cornerRadius: Agrume.Radius.field, style: .continuous)
                        .strokeBorder(isSelected ? Agrume.juice : Agrume.line, lineWidth: isSelected ? 2 : 1))
                Text(title)
                    .font(.ui(12, isSelected ? .semibold : .regular))
                    .foregroundStyle(isSelected ? Agrume.ink : Agrume.inkSoft)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

/// Mini-aperçu des deux formes de fenêtre.
private struct WindowPreview: View {
    let style: WindowStyle

    var body: some View {
        switch style {
        case .classic:
            HStack(spacing: 0) {
                Rectangle().fill(Agrume.pulpSoft).frame(width: 14)
                Rectangle().fill(Agrume.paper)
            }
            .frame(width: 54, height: 38)
            .clipShape(RoundedRectangle(cornerRadius: 5, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 5, style: .continuous).strokeBorder(Agrume.lineStrong))
        case .citron:
            ZStack {
                Circle().fill(Agrume.sliceRind)
                Circle().fill(Agrume.slicePith).padding(3)
                ForEach(0..<7) { i in
                    Wedge(start: .degrees(Double(i) * 360 / 7 - 90 + 3), end: .degrees(Double(i + 1) * 360 / 7 - 90 - 3),
                          inner: 9, outer: 21)
                        .fill(i == 0 ? Agrume.pulp : Agrume.paper)
                }
                Circle().fill(Agrume.paper).overlay(Circle().strokeBorder(Agrume.line)).frame(width: 16, height: 16)
            }
            .frame(width: 50, height: 50)
        }
    }
}

private struct CleaningSettings: View {
    @Environment(LemonSettings.self) private var settings

    var body: some View {
        @Bindable var settings = settings
        Form {
            Section {
                Picker("Suppression des caches", selection: $settings.removalMode) {
                    ForEach(RemovalMode.allCases) { mode in
                        Text("\(mode.title) — \(mode.detail)").tag(mode)
                    }
                }
                .pickerStyle(.radioGroup)
            }
            Section {
                if settings.protectedPaths.isEmpty {
                    Text("Les dossiers marqués « Ne jamais nettoyer » pendant la revue apparaîtront ici. Les protections intégrées de Lemon restent toujours actives.")
                        .font(.callout).foregroundStyle(.secondary)
                }
                ForEach(settings.protectedPaths, id: \.self) { path in
                    HStack {
                        Image(systemName: "lock.fill").foregroundStyle(Agrume.inkFaint)
                        Text(path.abbreviatingHome).lineLimit(1).truncationMode(.middle)
                        Spacer()
                        Button("Retirer") { settings.unprotect(path) }
                    }
                }
            } header: {
                Text("Éléments protégés")
            }
        }
        .formStyle(.grouped)
    }
}

private struct PermissionSettings: View {
    @State private var fda = Permissions.hasFullDiskAccess

    var body: some View {
        Form {
            Section {
                HStack {
                    VStack(alignment: .leading, spacing: 3) {
                        Text("Accès complet au disque")
                        Text(fda ? "Accordé. Les analyses incluent les caches des conteneurs et du support d'apps."
                                 : "Optionnel. Débloque les caches protégés, la Corbeille et Safari.")
                            .font(.callout).foregroundStyle(.secondary)
                    }
                    Spacer()
                    if fda {
                        Label("Accordé", systemImage: "checkmark.circle.fill").foregroundStyle(Agrume.leaf)
                    } else {
                        Button("Ouvrir Réglages") { Permissions.openFullDiskAccessSettings() }
                    }
                }
                if !fda {
                    Text("Après l'avoir accordé, quittez et rouvrez Lemon pour l'appliquer.")
                        .font(.callout).foregroundStyle(.secondary)
                    Button("Vérifier à nouveau") { fda = Permissions.hasFullDiskAccess }
                }
            }
            Section {
                Text("Les tâches marquées d’un cadenas (cache DNS, purge mémoire, éléments système d'une app) demandent votre mot de passe via la fenêtre standard de macOS, une seule fois par lot.")
                    .font(.callout).foregroundStyle(.secondary)
            } header: { Text("Droits administrateur") }
            if FanController.shared.isSupported {
                FanHelperSettings()
            }
        }
        .formStyle(.grouped)
    }
}

private struct FanHelperSettings: View {
    @State private var fans = FanController.shared
    @State private var working = false

    var body: some View {
        Section {
            HStack {
                VStack(alignment: .leading, spacing: 3) {
                    Text("Assistant ventilateurs")
                    Text(fans.helperInstalled
                         ? "Installé. Il ne force les ventilateurs que pendant que Lemon est ouvert, et rend la main à macOS en veille ou à la fermeture."
                         : "Non installé. Il sera proposé au premier réglage manuel des ventilateurs.")
                        .font(.callout).foregroundStyle(.secondary)
                }
                Spacer()
                if fans.helperInstalled {
                    Button("Désinstaller") {
                        working = true
                        Task { await fans.uninstallHelper(); working = false }
                    }
                    .disabled(working)
                }
            }
        } header: { Text("Ventilateurs") }
    }
}
