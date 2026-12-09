import AppKit
import Foundation
import Observation

/// Lit les ventilateurs et pilote l'assistant root qui écrit dans le SMC.
/// Le mode manuel ne tient que tant que Lemon est ouvert : à la fermeture, en veille
/// ou si la connexion se rompt, macOS reprend la main.
@Observable @MainActor
final class FanController {
    static let shared = FanController()

    private(set) var fans: [FanReading] = []
    private(set) var mode: FanMode = .auto
    private(set) var pending: FanMode?
    private(set) var message: String?
    private(set) var helperInstalled = FileManager.default.fileExists(atPath: FanHelperInfo.installedBinary)

    /// Faux sur les Mac sans ventilateur (MacBook Air M1 et suivants) : la fonction est alors masquée.
    let isSupported: Bool

    @ObservationIgnored private let smc = SMC.shared
    @ObservationIgnored private var connection: NSXPCConnection?
    @ObservationIgnored private var sleepObserver: Any?
    @ObservationIgnored private var tick = 0

    private init() {
        isSupported = (SMC.shared?.fanCount ?? 0) > 0
        guard isSupported else { return }
        fans = smc?.fans() ?? []
        sleepObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.willSleepNotification, object: nil, queue: .main) { _ in
            MainActor.assumeIsolated { FanController.shared.releaseForSleep() }
        }
    }

    /// Appelé par le moniteur système toutes les deux secondes.
    func sample() {
        guard isSupported, let smc else { return }
        tick += 1
        Task.detached(priority: .utility) {
            let readings = smc.fans()
            await MainActor.run { FanController.shared.fans = readings }
        }
        // L'assistant peut avoir rendu la main de lui-même (refus répétés du SMC).
        if mode != .auto, pending == nil, tick % 3 == 0 { verifyHelperMode() }
    }

    var summary: String {
        guard !fans.isEmpty else { return "—" }
        return fans.map { Self.rpm($0.actual) }.joined(separator: " · ")
    }

    static func rpm(_ value: Double) -> String {
        value < 1 ? "À l'arrêt" : "\(Int(value.rounded()).formatted(.number.locale(Locale(identifier: "fr_FR")))) tr/min"
    }

    // MARK: Changement de mode

    func select(_ newMode: FanMode) {
        guard isSupported, pending == nil, newMode != mode else { return }
        pending = newMode
        message = nil
        Task {
            defer { pending = nil }
            if newMode != .auto {
                guard await ensureHelper() else { return }
            } else if connection == nil {
                // Rien n'est forcé par Lemon : macOS a déjà la main.
                mode = .auto
                return
            }
            if let error = await send(newMode) {
                message = error
                mode = .auto
            } else {
                mode = newMode
            }
        }
    }

    /// Rend la main à macOS avant la veille ; le mode reste à choisir au réveil.
    private func releaseForSleep() {
        guard mode != .auto else { return }
        mode = .auto
        message = "Ventilateurs rendus à macOS pour la mise en veille."
        Task { _ = await send(.auto) }
    }

    /// À la fermeture de Lemon : demande explicite, en plus de la coupure de connexion.
    func releaseOnQuit() {
        guard mode != .auto, let connection else { return }
        let proxy = connection.synchronousRemoteObjectProxyWithErrorHandler { _ in } as? FanHelperProtocol
        proxy?.setMode(FanMode.auto.rawValue) { _ in }
        connection.invalidate()
    }

    // MARK: XPC

    private func makeConnection() -> NSXPCConnection {
        if let connection { return connection }
        let c = NSXPCConnection(machServiceName: FanHelperInfo.label, options: .privileged)
        c.remoteObjectInterface = NSXPCInterface(with: FanHelperProtocol.self)
        let id = ObjectIdentifier(c)
        c.invalidationHandler = {
            Task { @MainActor in FanController.shared.connectionLost(id) }
        }
        c.interruptionHandler = {
            // L'assistant a redémarré : il est revenu en automatique.
            Task { @MainActor in FanController.shared.connectionLost(id) }
        }
        c.resume()
        connection = c
        return c
    }

    private func connectionLost(_ id: ObjectIdentifier) {
        // Une ancienne connexion, déjà remplacée, ne doit pas couper la nouvelle.
        guard let connection, ObjectIdentifier(connection) == id else { return }
        self.connection = nil
        connection.invalidate()
        if mode != .auto {
            mode = .auto
            message = "La liaison avec l'assistant s'est rompue : macOS a repris la main."
        }
    }

    private func send(_ mode: FanMode) async -> String? {
        let c = makeConnection()
        return await withCheckedContinuation { (cont: CheckedContinuation<String?, Never>) in
            let once = Once(cont)
            let proxy = c.remoteObjectProxyWithErrorHandler { error in
                once.resume("L'assistant ventilateurs ne répond pas (\(error.localizedDescription)).")
            } as? FanHelperProtocol
            guard let proxy else { return once.resume("Assistant ventilateurs introuvable.") }
            proxy.setMode(mode.rawValue) { error in once.resume(error) }
        }
    }

    private func helperVersion() async -> (mode: FanMode, version: Int)? {
        guard FileManager.default.fileExists(atPath: FanHelperInfo.installedBinary) else { return nil }
        let c = makeConnection()
        return await withCheckedContinuation { (cont: CheckedContinuation<(FanMode, Int)?, Never>) in
            let once = Once(cont)
            let proxy = c.remoteObjectProxyWithErrorHandler { _ in once.resume(nil) } as? FanHelperProtocol
            guard let proxy else { return once.resume(nil) }
            proxy.status { raw, version in once.resume((FanMode(rawValue: raw) ?? .auto, version)) }
        }
    }

    private func verifyHelperMode() {
        Task {
            guard let status = await helperVersion() else { return }
            if status.mode == .auto, mode != .auto, pending == nil {
                mode = .auto
                message = "Le Mac n'a pas maintenu le réglage : retour en automatique."
            }
        }
    }

    // MARK: Installation de l'assistant

    private var bundledHelper: URL {
        Bundle.main.bundleURL.appendingPathComponent("Contents/Library/LaunchServices/\(FanHelperInfo.label)")
    }

    /// Installe (ou met à jour) l'assistant root ; une seule demande de mot de passe.
    private func ensureHelper() async -> Bool {
        if let status = await helperVersion(), status.version == FanHelperInfo.version { return true }
        connection?.invalidate()
        connection = nil
        guard FileManager.default.fileExists(atPath: bundledHelper.path) else {
            message = "Assistant ventilateurs absent de l'application."
            return false
        }
        let result = await Shell.admin(installScript())
        helperInstalled = FileManager.default.fileExists(atPath: FanHelperInfo.installedBinary)
        if !result.ok {
            message = Shell.userCancelled(result) ? nil : "Installation de l'assistant impossible : \(result.err.trimmingCharacters(in: .whitespacesAndNewlines))"
            return false
        }
        // Laisse à launchd le temps d'enregistrer le service.
        for _ in 0..<10 {
            if let status = await helperVersion(), status.version == FanHelperInfo.version { return true }
            connection?.invalidate()
            connection = nil
            try? await Task.sleep(for: .milliseconds(300))
        }
        message = "L'assistant ventilateurs est installé mais ne répond pas."
        return false
    }

    func uninstallHelper() async {
        if mode != .auto { _ = await send(.auto); mode = .auto }
        connection?.invalidate()
        connection = nil
        let label = FanHelperInfo.label
        let script = """
        launchctl bootout system/\(label) 2>/dev/null || true
        rm -f \(Shell.quote(FanHelperInfo.installedPlist)) \(Shell.quote(FanHelperInfo.installedBinary))
        """
        let result = await Shell.admin(script)
        helperInstalled = FileManager.default.fileExists(atPath: FanHelperInfo.installedBinary)
        if !result.ok, !Shell.userCancelled(result) { message = "Désinstallation impossible." }
    }

    private func installScript() -> String {
        let label = FanHelperInfo.label
        let plist: [String: Any] = [
            "Label": label,
            "Program": FanHelperInfo.installedBinary,
            "MachServices": [label: true],
            "ProcessType": "Interactive",
        ]
        let data = (try? PropertyListSerialization.data(fromPropertyList: plist, format: .xml, options: 0)) ?? Data()
        let staged = FileManager.default.temporaryDirectory.appendingPathComponent("\(label).plist")
        try? data.write(to: staged)
        let binary = Shell.quote(FanHelperInfo.installedBinary)
        let daemon = Shell.quote(FanHelperInfo.installedPlist)
        return """
        set -e
        launchctl bootout system/\(label) 2>/dev/null || true
        mkdir -p /Library/PrivilegedHelperTools
        cp -f \(Shell.quote(bundledHelper.path)) \(binary)
        chown root:wheel \(binary)
        chmod 755 \(binary)
        cp -f \(Shell.quote(staged.path)) \(daemon)
        chown root:wheel \(daemon)
        chmod 644 \(daemon)
        launchctl bootstrap system \(daemon)
        """
    }
}

/// Garantit qu'une continuation n'est reprise qu'une fois (réponse et erreur XPC peuvent se croiser).
private final class Once<T>: @unchecked Sendable {
    private var continuation: CheckedContinuation<T, Never>?
    private let lock = NSLock()
    init(_ continuation: CheckedContinuation<T, Never>) { self.continuation = continuation }
    func resume(_ value: T) {
        lock.withLock {
            continuation?.resume(returning: value)
            continuation = nil
        }
    }
}
