import Foundation

enum OptimizeGroup: String, CaseIterable, Identifiable {
    case maintenance = "Entretien du système"
    case launch = "Vitesse de lancement"
    case databases = "Bases de données"
    case network = "Réseau et recherche"
    var id: String { rawValue }

    var symbol: String {
        switch self {
        case .maintenance: "wrench.and.screwdriver"
        case .launch: "hare"
        case .databases: "cylinder.split.1x2"
        case .network: "antenna.radiowaves.left.and.right"
        }
    }
}

enum TaskOutcome: Equatable {
    case done(String)
    case skipped(String)
    case failed(String)
}

struct OptimizeTask: Identifiable {
    let id: String
    let title: String
    let detail: String
    let group: OptimizeGroup
    var defaultOn = true
    /// Commande exécutée avec les droits administrateur (regroupées en une seule demande).
    var adminCommand: String? = nil
    /// Raison de sauter la tâche si elle n'est pas utile maintenant.
    var precheck: (@Sendable () -> String?)? = nil
    /// Tâche sans privilèges.
    var run: (@Sendable () async -> TaskOutcome)? = nil

    var needsAdmin: Bool { adminCommand != nil }
}

enum OptimizeCatalog {
    static let lsregister = "/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister"

    static let tasks: [OptimizeTask] = [
        // Entretien
        OptimizeTask(id: "plists", title: "Réparer les préférences corrompues",
                     detail: "Les fichiers de réglages illisibles partent à la Corbeille ; macOS les recrée au prochain lancement.",
                     group: .maintenance, run: {
            var broken = 0
            for path in DiskUsage.children(of: homePath + "/Library/Preferences") where path.hasSuffix(".plist") {
                guard let data = FileManager.default.contents(atPath: path), !data.isEmpty else { continue }
                if (try? PropertyListSerialization.propertyList(from: data, format: nil)) == nil {
                    if FileRemover.remove(path, mode: .trash) == nil { broken += 1 }
                }
            }
            return .done(broken == 0 ? "Aucune préférence corrompue" : "\(Fmt.plural(broken, "fichier réparé", "fichiers réparés"))")
        }),
        OptimizeTask(id: "agents", title: "Retirer les agents de démarrage cassés",
                     detail: "Supprime les LaunchAgents dont le programme n'existe plus.",
                     group: .maintenance, run: {
            let broken = StartupScanner.scan().filter { $0.scope == .user && $0.programMissing }
            var removed = 0
            for item in broken where await StartupScanner.remove(item) == nil { removed += 1 }
            return .done(removed == 0 ? "Aucun agent cassé" : "\(Fmt.plural(removed, "agent retiré", "agents retirés"))")
        }),
        OptimizeTask(id: "savedstate", title: "Oublier les anciens états de fenêtres",
                     detail: "Efface les dispositions de fenêtres de plus d'un mois. Celles d'hier sont conservées.",
                     group: .maintenance, run: {
            let limit = Date().addingTimeInterval(-30 * 86_400)
            var removed = 0
            for path in DiskUsage.children(of: homePath + "/Library/Saved Application State") {
                if let date = DiskUsage.modificationDate(path), date < limit, FileRemover.remove(path, mode: .permanent) == nil { removed += 1 }
            }
            return .done(removed == 0 ? "Rien d'ancien" : "\(Fmt.plural(removed, "état effacé", "états effacés"))")
        }),
        OptimizeTask(id: "memory", title: "Libérer la mémoire inactive",
                     detail: "Purge les pages mémoire inactives quand le Mac est sous pression.",
                     group: .maintenance, adminCommand: "/usr/sbin/purge",
                     precheck: { Probe.memory().pressureLevel <= 1 ? "La pression mémoire est normale, purge inutile." : nil }),
        OptimizeTask(id: "periodic", title: "Lancer la maintenance périodique",
                     detail: "Déclenche les scripts quotidiens, hebdomadaires et mensuels de macOS.",
                     group: .maintenance, defaultOn: false, adminCommand: "periodic daily weekly monthly",
                     precheck: { DiskUsage.exists("/usr/sbin/periodic") ? nil : "Outil indisponible sur ce Mac." }),

        // Lancement
        OptimizeTask(id: "launchservices", title: "Reconstruire la base « Ouvrir avec »",
                     detail: "Corrige les doublons et les apps fantômes dans le menu Ouvrir avec.",
                     group: .launch, run: {
            let r = await Shell.run(lsregister, ["-r", "-domain", "local", "-domain", "system", "-domain", "user"], timeout: 300)
            return r.ok ? .done("Base reconstruite") : .failed(r.err.isEmpty ? "Code \(r.status)" : r.err)
        }),
        OptimizeTask(id: "quicklook", title: "Reconstruire les aperçus QuickLook",
                     detail: "Répare les aperçus et vignettes du Finder qui ne s'affichent plus.",
                     group: .launch, run: {
            _ = await Shell.run("/usr/bin/qlmanage", ["-r"])
            let r = await Shell.run("/usr/bin/qlmanage", ["-r", "cache"])
            return r.ok ? .done("Aperçus réinitialisés") : .failed(r.err)
        }),
        OptimizeTask(id: "fonts", title: "Reconstruire le cache des polices",
                     detail: "Corrige les polices manquantes ou mal affichées dans certaines apps.",
                     group: .launch, defaultOn: false, run: {
            let r = await Shell.run("/usr/bin/atsutil", ["databases", "-removeUser"])
            _ = await Shell.run("/usr/bin/atsutil", ["server", "-shutdown"])
            _ = await Shell.run("/usr/bin/atsutil", ["server", "-ping"])
            return r.ok ? .done("Cache des polices vidé") : .skipped("atsutil indisponible")
        }),
        OptimizeTask(id: "sfl", title: "Nettoyer les listes de documents récents",
                     detail: "Retire les fichiers .sfl vides qui perturbent la barre latérale du Finder.",
                     group: .launch, run: {
            var removed = 0
            let root = homePath + "/Library/Application Support/com.apple.sharedfilelist"
            if let e = FileManager.default.enumerator(atPath: root) {
                for case let rel as String in e where rel.hasSuffix(".sfl2") || rel.hasSuffix(".sfl3") || rel.hasSuffix(".sfl4") {
                    let path = root + "/" + rel
                    let size = (try? FileManager.default.attributesOfItem(atPath: path)[.size] as? Int) ?? 1
                    if size == 0, FileRemover.remove(path, mode: .permanent) == nil { removed += 1 }
                }
            }
            return .done(removed == 0 ? "Listes en bon état" : "\(Fmt.plural(removed, "liste vide retirée", "listes vides retirées"))")
        }),

        // Bases de données
        OptimizeTask(id: "quarantine", title: "Effacer l'historique de quarantaine",
                     detail: "Vide l'historique des fichiers téléchargés que macOS conserve.",
                     group: .databases, run: {
            let db = homePath + "/Library/Preferences/com.apple.LaunchServices.QuarantineEventsV2"
            guard DiskUsage.exists(db) else { return .skipped("Aucun historique") }
            let r = await Shell.run("/usr/bin/sqlite3", [db, "DELETE FROM LSQuarantineEvent; VACUUM;"])
            return r.ok ? .done("Historique effacé") : .failed(r.err)
        }),
        OptimizeTask(id: "dsstore", title: "Plus de .DS_Store sur réseau et USB",
                     detail: "Empêche macOS de semer des fichiers .DS_Store sur les partages SMB/NAS et les clés USB.",
                     group: .databases, run: {
            let a = await Shell.run("/usr/bin/defaults", ["write", "com.apple.desktopservices", "DSDontWriteNetworkStores", "-bool", "true"])
            let b = await Shell.run("/usr/bin/defaults", ["write", "com.apple.desktopservices", "DSDontWriteUSBStores", "-bool", "true"])
            return a.ok && b.ok ? .done("Réglage appliqué") : .failed(a.err + b.err)
        }),

        // Réseau & recherche
        OptimizeTask(id: "dns", title: "Vider le cache DNS",
                     detail: "Aide les sites à se charger correctement après un changement de Wi-Fi ou de VPN.",
                     group: .network, adminCommand: "dscacheutil -flushcache; killall -HUP mDNSResponder"),
        OptimizeTask(id: "spotlight", title: "Réindexer Spotlight",
                     detail: "Reconstruit l'index de recherche si Spotlight trouve mal vos fichiers. Prend du temps.",
                     group: .network, defaultOn: false, adminCommand: "mdutil -E /"),
    ]

    struct QuickFix: Identifiable {
        let id: String
        let title: String
        let symbol: String
        let process: String
    }

    static let quickFixes: [QuickFix] = [
        QuickFix(id: "dock", title: "Dock", symbol: "dock.rectangle", process: "Dock"),
        QuickFix(id: "finder", title: "Finder", symbol: "folder", process: "Finder"),
        QuickFix(id: "menubar", title: "Barre des menus", symbol: "menubar.rectangle", process: "SystemUIServer"),
        QuickFix(id: "notif", title: "Notifications", symbol: "bell.badge", process: "NotificationCenter"),
        QuickFix(id: "airdrop", title: "AirDrop", symbol: "dot.radiowaves.left.and.right", process: "sharingd"),
        QuickFix(id: "icloud", title: "Synchro iCloud", symbol: "icloud", process: "bird"),
        QuickFix(id: "input", title: "Saisie", symbol: "keyboard", process: "TextInputMenuAgent"),
        QuickFix(id: "spotlight", title: "Spotlight", symbol: "magnifyingglass", process: "Spotlight"),
    ]
}
