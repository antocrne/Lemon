import SwiftUI
import AppKit
import Observation

enum AppSection: String, CaseIterable, Identifiable, Hashable {
    case clean, apps, optimize, analyze, status, speed, doctor

    var id: String { rawValue }

    var title: String {
        switch self {
        case .clean: "Nettoyer"
        case .apps: "Applications"
        case .optimize: "Optimiser"
        case .analyze: "Espace disque"
        case .status: "Moniteur"
        case .speed: "Connexion"
        case .doctor: "Bilan"
        }
    }

    var symbol: String {
        switch self {
        case .clean: "sparkles"
        case .apps: "square.grid.2x2"
        case .optimize: "bolt.heart"
        case .analyze: "chart.pie"
        case .status: "waveform.path.ecg"
        case .speed: "speedometer"
        case .doctor: "stethoscope"
        }
    }

    var tint: Color {
        switch self {
        case .clean: Citrus.zest
        case .apps: Citrus.orange
        case .optimize: Citrus.lime
        case .analyze: Citrus.grapefruit
        case .status: Citrus.sky
        case .speed: Citrus.kumquat
        case .doctor: Citrus.bergamot
        }
    }
}

@Observable @MainActor
final class Router {
    static let shared = Router()
    var section: AppSection = .clean
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        Task { @MainActor in SystemMonitor.shared.start() }
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        !LemonSettings.shared.showMenuBar
    }

    func applicationWillTerminate(_ notification: Notification) {
        MainActor.assumeIsolated {
            KeepAwake.shared.stop()
            CleanScreenController.shared.stop()
        }
    }
}

@main
struct LemonApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    @State private var monitor = SystemMonitor.shared
    @State private var settings = LemonSettings.shared
    @State private var router = Router.shared

    init() {
        DisplayFont.register()
    }

    var body: some Scene {
        Window("Lemon", id: "main") {
            RootView()
                .environment(monitor)
                .environment(settings)
                .environment(router)
                .frame(minWidth: 1000, minHeight: 660)
                .tint(Agrume.ink)
        }
        .windowStyle(.hiddenTitleBar)
        .defaultSize(width: 1160, height: 780)
        .commands {
            CommandGroup(after: .sidebar) {
                ForEach(Array(AppSection.allCases.enumerated()), id: \.element) { index, section in
                    Button(section.title) { router.section = section }
                        .keyboardShortcut(KeyEquivalent(Character("\(index + 1)")), modifiers: .command)
                }
            }
        }

        MenuBarExtra(isInserted: $settings.showMenuBar) {
            MenuBarPanel()
                .environment(monitor)
                .environment(settings)
                .environment(router)
        } label: {
            MenuBarLabel()
                .environment(monitor)
                .environment(settings)
        }
        .menuBarExtraStyle(.window)

        Settings {
            SettingsView().environment(settings)
        }
    }
}
