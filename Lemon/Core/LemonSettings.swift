import Foundation
import Observation
import ServiceManagement

@Observable
final class LemonSettings {
    static let shared = LemonSettings()
    @ObservationIgnored private let defaults = UserDefaults.standard

    var removalMode: RemovalMode {
        didSet { defaults.set(removalMode.rawValue, forKey: "removalMode") }
    }
    var showMenuBar: Bool {
        didSet { defaults.set(showMenuBar, forKey: "showMenuBar") }
    }
    var menuBarShowsCPU: Bool {
        didSet { defaults.set(menuBarShowsCPU, forKey: "menuBarShowsCPU") }
    }
    var menuBarShowsTemperature: Bool {
        didSet { defaults.set(menuBarShowsTemperature, forKey: "menuBarShowsTemperature") }
    }
    var protectedPaths: [String] {
        didSet { defaults.set(protectedPaths, forKey: "protectedPaths") }
    }
    var cleanScreenSeconds: Int {
        didSet { defaults.set(cleanScreenSeconds, forKey: "cleanScreenSeconds") }
    }
    var totalCleaned: Int64 {
        didSet { defaults.set(totalCleaned, forKey: "totalCleaned") }
    }
    var lastCleanDate: Date? {
        didSet { defaults.set(lastCleanDate, forKey: "lastCleanDate") }
    }
    var optimizeRuns: Int {
        didSet { defaults.set(optimizeRuns, forKey: "optimizeRuns") }
    }
    var appsRemoved: Int {
        didSet { defaults.set(appsRemoved, forKey: "appsRemoved") }
    }

    var launchAtLogin: Bool {
        get { SMAppService.mainApp.status == .enabled }
        set {
            do {
                if newValue { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
            } catch {
                NSLog("Lemon: connexion automatique impossible — \(error.localizedDescription)")
            }
        }
    }

    private init() {
        removalMode = RemovalMode(rawValue: defaults.string(forKey: "removalMode") ?? "") ?? .trash
        showMenuBar = defaults.object(forKey: "showMenuBar") as? Bool ?? true
        menuBarShowsCPU = defaults.object(forKey: "menuBarShowsCPU") as? Bool ?? true
        menuBarShowsTemperature = defaults.bool(forKey: "menuBarShowsTemperature")
        protectedPaths = defaults.stringArray(forKey: "protectedPaths") ?? []
        cleanScreenSeconds = defaults.object(forKey: "cleanScreenSeconds") as? Int ?? 60
        totalCleaned = (defaults.object(forKey: "totalCleaned") as? NSNumber)?.int64Value ?? 0
        lastCleanDate = defaults.object(forKey: "lastCleanDate") as? Date
        optimizeRuns = defaults.integer(forKey: "optimizeRuns")
        appsRemoved = defaults.integer(forKey: "appsRemoved")
    }

    func protect(_ path: String) {
        guard !protectedPaths.contains(path) else { return }
        protectedPaths.append(path)
    }

    func unprotect(_ path: String) {
        protectedPaths.removeAll { $0 == path }
    }
}
