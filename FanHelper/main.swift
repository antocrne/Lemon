import Foundation

// Assistant root de Lemon : seul processus autorisé à écrire dans le SMC.
// Lancé à la demande par launchd (service Mach), il rend toujours la main à macOS
// quand Lemon se déconnecte, quand il reçoit SIGTERM ou quand il démarre.

final class FanService: NSObject, FanHelperProtocol, NSXPCListenerDelegate {
    private let queue = DispatchQueue(label: "com.antoine.Lemon.FanHelper.state")
    private let smc = SMC()
    private var mode: FanMode = .auto
    /// Connexion qui a demandé le mode manuel : sa fermeture ramène en automatique.
    private weak var owner: NSXPCConnection?
    private var connections = 0
    private var failures = 0
    private var lastActivity = Date()
    private var timer: DispatchSourceTimer?

    func start() {
        queue.sync { _ = applyAuto() }
        let timer = DispatchSource.makeTimerSource(queue: queue)
        timer.schedule(deadline: .now() + 3, repeating: 3)
        timer.setEventHandler { [weak self] in self?.maintain() }
        timer.resume()
        self.timer = timer
    }

    // MARK: XPC

    func listener(_ listener: NSXPCListener, shouldAcceptNewConnection connection: NSXPCConnection) -> Bool {
        connection.setCodeSigningRequirement(FanHelperInfo.clientRequirement)
        connection.exportedInterface = NSXPCInterface(with: FanHelperProtocol.self)
        connection.exportedObject = self
        connection.invalidationHandler = { [weak self, weak connection] in
            self?.queue.async { self?.closed(connection) }
        }
        queue.sync { connections += 1; lastActivity = Date() }
        connection.resume()
        return true
    }

    func setMode(_ rawMode: Int, reply: @escaping (String?) -> Void) {
        let caller = NSXPCConnection.current()
        queue.async { [self] in
            lastActivity = Date()
            guard let requested = FanMode(rawValue: rawMode) else { return reply("Mode inconnu.") }
            guard smc != nil else { return reply("Le contrôleur du système (SMC) est inaccessible.") }
            if requested == .auto {
                mode = .auto
                owner = nil
                return reply(applyAuto() ? nil : "Impossible de rendre la main à macOS.")
            }
            if applyManual(requested) {
                mode = requested
                owner = caller
                failures = 0
                reply(nil)
            } else {
                _ = applyAuto()
                mode = .auto
                owner = nil
                reply("Le Mac a refusé ce réglage des ventilateurs.")
            }
        }
    }

    func status(reply: @escaping (Int, Int) -> Void) {
        queue.async { [self] in reply(mode.rawValue, FanHelperInfo.version) }
    }

    private func closed(_ connection: NSXPCConnection?) {
        connections = max(0, connections - 1)
        lastActivity = Date()
        // La connexion propriétaire disparaît (Lemon quitte ou plante) : retour à l'automatique.
        if mode != .auto, owner == nil || owner === connection {
            mode = .auto
            owner = nil
            _ = applyAuto()
        }
    }

    // MARK: SMC

    private func applyAuto() -> Bool {
        guard let smc else { return false }
        var ok = true
        for fan in 0..<smc.fanCount {
            if let key = smc.modeKey(for: fan) {
                ok = smc.write(key, 0) && ok
            } else if let mask = smc.number("FS! ") {
                ok = smc.write("FS! ", Double(Int(mask) & ~(1 << fan))) && ok
            }
        }
        if smc.exists("Ftst") { smc.write("Ftst", 0) }
        return ok
    }

    private func applyManual(_ mode: FanMode) -> Bool {
        guard let smc, let fraction = mode.rangeFraction else { return false }
        let count = smc.fanCount
        guard count > 0 else { return false }
        // Certaines générations Apple Silicon exigent ce déverrouillage avant tout pilotage.
        if smc.exists("Ftst") { smc.write("Ftst", 1) }
        for fan in 0..<count {
            guard let max = smc.number("F\(fan)Mx"), max > 0 else { return false }
            let min = smc.number("F\(fan)Mn") ?? 0
            let target = min + (max - min) * fraction
            guard forceManual(smc, fan), smc.write("F\(fan)Tg", target) else { return false }
        }
        return true
    }

    private func forceManual(_ smc: SMC, _ fan: Int) -> Bool {
        for attempt in 0..<5 {
            let written: Bool
            if let key = smc.modeKey(for: fan) {
                written = smc.write(key, 1)
            } else if let mask = smc.number("FS! ") {
                written = smc.write("FS! ", Double(Int(mask) | (1 << fan)))
            } else {
                return false
            }
            if written, smc.fanIsForced(fan) { return true }
            if attempt < 4 { Thread.sleep(forTimeInterval: 0.2) }
        }
        return false
    }

    /// Le système peut reprendre la main (veille, gestion thermique) : on réapplique,
    /// et après trois échecs consécutifs on rend définitivement la main à macOS.
    private func maintain() {
        guard let smc else { return }
        if mode == .auto {
            if connections == 0, Date().timeIntervalSince(lastActivity) > 60 { exit(0) }
            return
        }
        guard let fraction = mode.rangeFraction else { return }
        let drifted = smc.fans().contains { fan in
            let target = fan.minimum + (fan.maximum - fan.minimum) * fraction
            return !fan.forced || abs((fan.target ?? 0) - target) > 50
        }
        guard drifted else { failures = 0; return }
        if applyManual(mode) {
            failures = 0
        } else {
            failures += 1
            if failures >= 3 {
                mode = .auto
                owner = nil
                _ = applyAuto()
            }
        }
    }

    func shutdown() {
        queue.sync { _ = applyAuto() }
    }
}

let service = FanService()
service.start()

signal(SIGTERM, SIG_IGN)
let termination = DispatchSource.makeSignalSource(signal: SIGTERM, queue: .main)
termination.setEventHandler {
    service.shutdown()
    exit(0)
}
termination.resume()

let listener = NSXPCListener(machServiceName: FanHelperInfo.label)
listener.delegate = service
listener.resume()
RunLoop.main.run()
