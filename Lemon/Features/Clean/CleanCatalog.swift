import SwiftUI

enum CleanCategory: String, CaseIterable, Identifiable {
    case system, apps, browsers, developer, ai, communication, cloud, design, logs, installers, misc, trash

    var id: String { rawValue }

    var title: String {
        switch self {
        case .system: "Caches système"
        case .apps: "Caches d'applications"
        case .browsers: "Navigateurs"
        case .developer: "Outils de développement"
        case .ai: "Outils d'IA"
        case .communication: "Messageries"
        case .cloud: "Stockage cloud"
        case .design: "Outils de design"
        case .logs: "Journaux"
        case .installers: "Installateurs oubliés"
        case .misc: "Divers"
        case .trash: "Corbeille"
        }
    }

    var subtitle: String {
        switch self {
        case .system: "Caches gérés par macOS, reconstruits automatiquement."
        case .apps: "Fichiers temporaires régénérés au prochain lancement."
        case .browsers: "Caches web. Cookies, sessions et historique restent intacts."
        case .developer: "Xcode, SwiftPM, npm, Homebrew… La prochaine compilation sera plus lente."
        case .ai: "Caches temporaires. Conversations, projets et modèles locaux sont conservés."
        case .communication: "Caches de chat. Les anciens médias devront être retéléchargés."
        case .cloud: "Caches de synchronisation, resynchronisés à la demande."
        case .design: "Caches des outils créatifs. Vos projets ne sont pas touchés."
        case .logs: "Journaux de diagnostic et rapports de plantage."
        case .installers: "Images disque et paquets d'installation déjà utilisés."
        case .misc: "Mises à jour iOS, pièces jointes Mail et autres restes."
        case .trash: "Vide définitivement la Corbeille."
        }
    }

    var symbol: String {
        switch self {
        case .system: "gearshape.2"
        case .apps: "square.stack.3d.up"
        case .browsers: "globe"
        case .developer: "hammer"
        case .ai: "brain"
        case .communication: "bubble.left.and.bubble.right"
        case .cloud: "icloud"
        case .design: "paintpalette"
        case .logs: "doc.text.magnifyingglass"
        case .installers: "shippingbox"
        case .misc: "tray.2"
        case .trash: "trash"
        }
    }

    var tint: Color {
        switch self {
        case .system: Citrus.bergamot
        case .apps: Citrus.zest
        case .browsers: Citrus.sky
        case .developer: Citrus.leaf
        case .ai: Citrus.fingerLime
        case .communication: Citrus.orange
        case .cloud: Citrus.sky
        case .design: Citrus.grapefruit
        case .logs: Citrus.sand
        case .installers: Citrus.kumquat
        case .misc: Citrus.yuzu
        case .trash: Citrus.bloodOrange
        }
    }
}

enum CleanSafety {
    /// Cache régénérable : sélectionné d'office.
    case safe
    /// Peut contenir un état utile : à vérifier, jamais coché automatiquement.
    case review
}

struct CleanRule {
    let id: String
    let name: String
    let category: CleanCategory
    let paths: [String]
    var safety: CleanSafety = .safe
    /// Bundle IDs qui doivent être fermés avant le nettoyage.
    var apps: [String] = []
    /// Vide le contenu du dossier au lieu de le supprimer.
    var contentsOnly = true
    /// Chaque correspondance devient un élément distinct (installateurs).
    var splitMatches = false
}

enum CleanCatalog {
    private static func electron(_ base: String) -> [String] {
        ["Cache", "Code Cache", "GPUCache", "DawnGraphiteCache", "DawnWebGPUCache", "Service Worker/CacheStorage"]
            .map { "~/Library/Application Support/\(base)/\($0)" }
    }

    private static func chromium(_ support: String, cache: String) -> [String] {
        ["~/Library/Caches/\(cache)",
         "~/Library/Application Support/\(support)/*/Code Cache",
         "~/Library/Application Support/\(support)/*/GPUCache",
         "~/Library/Application Support/\(support)/*/Service Worker/CacheStorage",
         "~/Library/Application Support/\(support)/GrShaderCache",
         "~/Library/Application Support/\(support)/ShaderCache"]
    }

    static let rules: [CleanRule] = [
        // Navigateurs
        CleanRule(id: "chrome", name: "Google Chrome", category: .browsers,
                  paths: chromium("Google/Chrome", cache: "Google/Chrome"), apps: ["com.google.Chrome"]),
        CleanRule(id: "safari", name: "Safari", category: .browsers,
                  paths: ["~/Library/Caches/com.apple.Safari", "~/Library/Containers/com.apple.Safari/Data/Library/Caches"],
                  apps: ["com.apple.Safari"]),
        CleanRule(id: "firefox", name: "Firefox", category: .browsers,
                  paths: ["~/Library/Caches/Firefox/Profiles/*/cache2", "~/Library/Caches/Mozilla"], apps: ["org.mozilla.firefox"]),
        CleanRule(id: "brave", name: "Brave", category: .browsers,
                  paths: chromium("BraveSoftware/Brave-Browser", cache: "BraveSoftware"), apps: ["com.brave.Browser"]),
        CleanRule(id: "edge", name: "Microsoft Edge", category: .browsers,
                  paths: chromium("Microsoft Edge", cache: "Microsoft Edge"), apps: ["com.microsoft.edgemac"]),
        CleanRule(id: "arc", name: "Arc", category: .browsers,
                  paths: ["~/Library/Caches/Arc", "~/Library/Caches/company.thebrowser.Browser",
                          "~/Library/Application Support/Arc/User Data/*/Code Cache",
                          "~/Library/Application Support/Arc/User Data/*/GPUCache"],
                  apps: ["company.thebrowser.Browser"]),
        CleanRule(id: "opera", name: "Opera", category: .browsers,
                  paths: ["~/Library/Caches/com.operasoftware.Opera", "~/Library/Application Support/com.operasoftware.Opera/Code Cache"],
                  apps: ["com.operasoftware.Opera"]),
        CleanRule(id: "vivaldi", name: "Vivaldi", category: .browsers,
                  paths: chromium("Vivaldi", cache: "Vivaldi"), apps: ["com.vivaldi.Vivaldi"]),
        CleanRule(id: "zen", name: "Zen", category: .browsers,
                  paths: ["~/Library/Caches/zen/Profiles/*/cache2"], apps: ["app.zen-browser.zen"]),

        // Développement
        CleanRule(id: "deriveddata", name: "Xcode · DerivedData", category: .developer,
                  paths: ["~/Library/Developer/Xcode/DerivedData"], apps: ["com.apple.dt.Xcode"]),
        CleanRule(id: "xcodecache", name: "Xcode · caches", category: .developer,
                  paths: ["~/Library/Caches/com.apple.dt.Xcode"], apps: ["com.apple.dt.Xcode"]),
        CleanRule(id: "simcaches", name: "Simulateurs · caches", category: .developer,
                  paths: ["~/Library/Developer/CoreSimulator/Caches"]),
        CleanRule(id: "devicesupport", name: "Xcode · symboles d'appareils", category: .developer,
                  paths: ["~/Library/Developer/Xcode/iOS DeviceSupport", "~/Library/Developer/Xcode/watchOS DeviceSupport",
                          "~/Library/Developer/Xcode/tvOS DeviceSupport", "~/Library/Developer/Xcode/visionOS DeviceSupport"],
                  safety: .review),
        CleanRule(id: "archives", name: "Xcode · archives", category: .developer,
                  paths: ["~/Library/Developer/Xcode/Archives"], safety: .review),
        CleanRule(id: "swiftpm", name: "Swift Package Manager", category: .developer,
                  paths: ["~/Library/Caches/org.swift.swiftpm"]),
        CleanRule(id: "npm", name: "npm", category: .developer, paths: ["~/.npm/_cacache"]),
        CleanRule(id: "yarn", name: "Yarn", category: .developer, paths: ["~/Library/Caches/Yarn"]),
        CleanRule(id: "pnpm", name: "pnpm", category: .developer, paths: ["~/Library/pnpm/store"], safety: .review),
        CleanRule(id: "bun", name: "Bun", category: .developer, paths: ["~/.bun/install/cache"]),
        CleanRule(id: "pip", name: "pip", category: .developer, paths: ["~/Library/Caches/pip", "~/.cache/pip"]),
        CleanRule(id: "homebrew", name: "Homebrew", category: .developer, paths: ["~/Library/Caches/Homebrew"]),
        CleanRule(id: "cocoapods", name: "CocoaPods", category: .developer, paths: ["~/Library/Caches/CocoaPods"]),
        CleanRule(id: "gobuild", name: "Go · cache de compilation", category: .developer, paths: ["~/Library/Caches/go-build"]),
        CleanRule(id: "cargo", name: "Cargo · registre", category: .developer, paths: ["~/.cargo/registry/cache"]),
        CleanRule(id: "gradle", name: "Gradle", category: .developer, paths: ["~/.gradle/caches"], safety: .review),
        CleanRule(id: "deno", name: "Deno", category: .developer, paths: ["~/Library/Caches/deno"]),
        CleanRule(id: "jetbrains", name: "JetBrains", category: .developer, paths: ["~/Library/Caches/JetBrains"]),
        CleanRule(id: "playwright", name: "Playwright · navigateurs", category: .developer,
                  paths: ["~/Library/Caches/ms-playwright"], safety: .review),
        CleanRule(id: "vscode", name: "Visual Studio Code", category: .developer,
                  paths: electron("Code") + ["~/Library/Application Support/Code/CachedData",
                                             "~/Library/Application Support/Code/CachedExtensionVSIXs"],
                  apps: ["com.microsoft.VSCode"]),

        // IA
        CleanRule(id: "claude", name: "Claude", category: .ai, paths: electron("Claude"),
                  apps: ["com.anthropic.claudefordesktop"]),
        CleanRule(id: "chatgpt", name: "ChatGPT", category: .ai,
                  paths: ["~/Library/Caches/com.openai.chat"] + electron("com.openai.chat"), apps: ["com.openai.chat"]),
        CleanRule(id: "cursor", name: "Cursor", category: .ai,
                  paths: electron("Cursor") + ["~/Library/Application Support/Cursor/CachedData"],
                  apps: ["com.todesktop.230313mzl4w4u92"]),
        CleanRule(id: "codex", name: "Codex", category: .ai, paths: electron("Codex"), apps: ["com.openai.codex"]),
        CleanRule(id: "windsurf", name: "Windsurf", category: .ai, paths: electron("Windsurf"), apps: ["com.exafunction.windsurf"]),

        // Messageries
        CleanRule(id: "slack", name: "Slack", category: .communication,
                  paths: electron("Slack") + ["~/Library/Containers/com.tinyspeck.slackmacgap/Data/Library/Application Support/Slack/Cache"],
                  apps: ["com.tinyspeck.slackmacgap"]),
        CleanRule(id: "discord", name: "Discord", category: .communication, paths: electron("discord"), apps: ["com.hnc.Discord"]),
        CleanRule(id: "teams", name: "Microsoft Teams", category: .communication,
                  paths: ["~/Library/Containers/com.microsoft.teams2/Data/Library/Caches"], apps: ["com.microsoft.teams2"]),
        CleanRule(id: "zoom", name: "Zoom", category: .communication, paths: ["~/Library/Caches/us.zoom.xos"], apps: ["us.zoom.xos"]),
        CleanRule(id: "whatsapp", name: "WhatsApp", category: .communication,
                  paths: ["~/Library/Caches/net.whatsapp.WhatsApp", "~/Library/Containers/net.whatsapp.WhatsApp/Data/Library/Caches"],
                  safety: .review, apps: ["net.whatsapp.WhatsApp"]),
        CleanRule(id: "spotify", name: "Spotify", category: .communication,
                  paths: ["~/Library/Caches/com.spotify.client", "~/Library/Application Support/Spotify/PersistentCache"],
                  apps: ["com.spotify.client"]),

        // Cloud
        CleanRule(id: "drivefs", name: "Google Drive", category: .cloud,
                  paths: ["~/Library/Application Support/Google/DriveFS/*/content_cache"], safety: .review,
                  apps: ["com.google.drivefs"]),
        CleanRule(id: "dropbox", name: "Dropbox", category: .cloud,
                  paths: ["~/Dropbox/.dropbox.cache", "~/Library/CloudStorage/Dropbox/.dropbox.cache"]),
        CleanRule(id: "onedrive", name: "OneDrive", category: .cloud,
                  paths: ["~/Library/Caches/com.microsoft.OneDrive", "~/Library/Containers/com.microsoft.OneDrive-mac/Data/Library/Caches"],
                  apps: ["com.microsoft.OneDrive"]),

        // Design
        CleanRule(id: "figma", name: "Figma", category: .design,
                  paths: ["~/Library/Caches/com.figma.Desktop"] + electron("Figma"), apps: ["com.figma.Desktop"]),
        CleanRule(id: "adobe", name: "Adobe · caches", category: .design, paths: ["~/Library/Caches/Adobe"]),
        CleanRule(id: "adobemedia", name: "Adobe · cache média", category: .design,
                  paths: ["~/Library/Application Support/Adobe/Common/Media Cache Files",
                          "~/Library/Application Support/Adobe/Common/Media Cache"], safety: .review),
        CleanRule(id: "sketch", name: "Sketch", category: .design,
                  paths: ["~/Library/Caches/com.bohemiancoding.sketch3"], apps: ["com.bohemiancoding.sketch3"]),

        // Journaux
        CleanRule(id: "crash", name: "Rapports de plantage", category: .logs,
                  paths: ["~/Library/Logs/DiagnosticReports", "~/Library/Application Support/CrashReporter"]),

        // Installateurs
        CleanRule(id: "installers", name: "Installateurs", category: .installers,
                  paths: ["~/Downloads/*.{dmg,pkg,mpkg,xip,iso}", "~/Desktop/*.{dmg,pkg,mpkg}",
                          "~/Documents/*.{dmg,pkg,mpkg}", "~/Downloads/*/*.{dmg,pkg}"],
                  safety: .review, contentsOnly: false, splitMatches: true),

        // Divers
        CleanRule(id: "iosupdates", name: "Mises à jour iPhone et iPad", category: .misc,
                  paths: ["~/Library/iTunes/iPhone Software Updates", "~/Library/iTunes/iPad Software Updates"]),
        CleanRule(id: "maildownloads", name: "Pièces jointes Mail ouvertes", category: .misc,
                  paths: ["~/Library/Containers/com.apple.mail/Data/Library/Mail Downloads"], apps: ["com.apple.mail"]),
        CleanRule(id: "iosbackups", name: "Sauvegardes iPhone et iPad", category: .misc,
                  paths: ["~/Library/Application Support/MobileSync/Backup"], safety: .review),

        // Corbeille
        CleanRule(id: "trash", name: "Corbeille", category: .trash, paths: ["~/.Trash"]),
    ]

    /// Caches que Lemon ne touche jamais (données de synchronisation, clés, état système sensible).
    static let blockedCacheNames: Set<String> = [
        "CloudKit", "FamilyCircle", "com.apple.HomeKit", "com.apple.homed", "com.apple.containermanagerd",
        "com.apple.ap.adprivacyd", "com.apple.akd", "com.apple.bird", "com.apple.cloudd", "com.apple.nsurlsessiond",
        "com.apple.iCloudHelper", "com.apple.CloudPhotosConfiguration", "com.apple.photoanalysisd",
        "com.apple.amsengagementd", "com.apple.passd", "com.apple.findmy.fmipcore", "com.apple.Music",
        "com.antoine.Lemon",
    ]
}
