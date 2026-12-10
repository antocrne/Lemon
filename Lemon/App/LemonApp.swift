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
}

@Observable @MainActor
final class Router {
    static let shared = Router()
    var section: AppSection = .clean

    /// Action `openWindow` capturée dans une scène SwiftUI : celle de l'environnement
    /// d'un `NSHostingView` autonome (fenêtre Citron) n'a aucun effet.
    @ObservationIgnored var openWindowAction: OpenWindowAction?

    /// Affiche la fenêtre classique sur l'écran demandé, qu'elle soit masquée ou fermée.
    func showMain(_ section: AppSection) {
        self.section = section
        if let openWindowAction {
            openWindowAction(id: "main")
        } else {
            NSApp.windows.first { $0.identifier?.rawValue.hasPrefix("main") == true }?.makeKeyAndOrderFront(nil)
        }
        NSApp.activate(ignoringOtherApps: true)
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        MainActor.assumeIsolated {
            SystemMonitor.shared.start()
            DockIcon.apply(LemonSettings.shared.dockIcon)
            if LemonSettings.shared.windowStyle == .citron {
                // La scène SwiftUI ouvre sa fenêtre au lancement : on la remplace par le citron.
                DispatchQueue.main.async {
                    CitronWindowController.closeClassicWindows()
                    CitronWindowController.shared.show()
                }
            }
        }
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        MainActor.assumeIsolated {
            guard LemonSettings.shared.windowStyle == .citron, !flag else { return true }
            CitronWindowController.shared.show()
            return false
        }
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        !LemonSettings.shared.showMenuBar
    }

    func applicationWillTerminate(_ notification: Notification) {
        MainActor.assumeIsolated {
            KeepAwake.shared.stop()
            FanController.shared.releaseOnQuit()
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
                .modifier(CaptureOpenWindow())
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
                .modifier(CaptureOpenWindow())
                .environment(monitor)
                .environment(settings)
        }
        .menuBarExtraStyle(.window)

        Settings {
            SettingsView().environment(settings)
        }
    }
}

/// Mémorise l'action `openWindow` d'une scène pour les fenêtres AppKit (Citron).
private struct CaptureOpenWindow: ViewModifier {
    @Environment(\.openWindow) private var openWindow

    func body(content: Content) -> some View {
        content.onAppear { Router.shared.openWindowAction = openWindow }
    }
}
