import SwiftUI

struct SettingsView: View {
    @Environment(LemonSettings.self) private var settings

    var body: some View {
        TabView {
            GeneralSettings().tabItem { Label("Général", systemImage: "gearshape") }
            CleaningSettings().tabItem { Label("Nettoyage", systemImage: "sparkles") }
            PermissionSettings().tabItem { Label("Permissions", systemImage: "lock.shield") }
        }
        .frame(width: 520, height: 420)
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
                Toggle("Afficher l'utilisation du processeur", isOn: $settings.menuBarShowsCPU)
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
