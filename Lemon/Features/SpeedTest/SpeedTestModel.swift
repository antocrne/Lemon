import Foundation
import Observation

// MARK: - Résultat

struct SpeedTestResult: Codable, Identifiable, Equatable {
    var id = UUID()
    var date: Date
    /// Débits en bits par seconde.
    var download: Double
    var upload: Double
    /// Latence au repos, en millisecondes.
    var idleLatency: Double?
    /// Réactivité sous charge, en allers-retours par minute (RPM).
    var downloadRPM: Double?
    var uploadRPM: Double?
    var interface: String
    var server: String?
    var bytesTransferred: Int64

    /// La réactivité retenue est la moins bonne des deux directions : c'est elle qui se ressent.
    var rpm: Double? { [downloadRPM, uploadRPM].compactMap { $0 }.filter { $0 > 0 }.min() }

    /// Latence quand la ligne est chargée, déduite des RPM.
    var loadedLatency: Double? { rpm.map { 60_000 / $0 } }

    var responsiveness: Responsiveness? { rpm.map(Responsiveness.init(rpm:)) }
}

enum Responsiveness {
    case low, medium, high

    /// Mêmes paliers que le résumé de `networkQuality`.
    init(rpm: Double) {
        self = rpm < 200 ? .low : (rpm < 1000 ? .medium : .high)
    }

    var title: String {
        switch self {
        case .low: "Faible"
        case .medium: "Moyenne"
        case .high: "Élevée"
        }
    }
}

// MARK: - Outil système

/// Pilote `networkQuality`, l'outil de mesure intégré à macOS (serveurs d'Apple, aucune clé ni service tiers).
enum NetworkQuality {
    static let path = "/usr/bin/networkQuality"

    struct Report: Decodable {
        var dlThroughput: Double?
        var ulThroughput: Double?
        var baseRtt: Double?
        var dlResponsiveness: Double?
        var ulResponsiveness: Double?
        var dlBytesTransferred: Int64?
        var ulBytesTransferred: Int64?
        var interfaceName: String?
        var testEndpoint: String?
        var other: Other?

        struct Other: Decodable {
            var interfaceType: [String: Int]?
            enum CodingKeys: String, CodingKey { case interfaceType = "interface-type" }
        }
    }

    enum Failure: LocalizedError {
        case unavailable
        case offline
        case failed(String)

        var errorDescription: String? {
            switch self {
            case .unavailable: "L'outil networkQuality est introuvable sur ce Mac."
            case .offline: "Aucune connexion internet n'a pu être mesurée. Vérifiez que vous êtes en ligne."
            case .failed(let message): message
            }
        }
    }

    /// Lance un test séquentiel (téléchargement puis envoi) limité à `maxSeconds`.
    static func run(maxSeconds: Int) async throws -> Report {
        guard FileManager.default.isExecutableFile(atPath: path) else { throw Failure.unavailable }
        let handle = ProcessHandle(path: path, args: ["-c", "-s", "-M", "\(maxSeconds)"])
        let output = try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { (cont: CheckedContinuation<Shell.Result, Error>) in
                DispatchQueue.global(qos: .userInitiated).async {
                    do { cont.resume(returning: try handle.runToEnd()) } catch { cont.resume(throwing: error) }
                }
            }
        } onCancel: {
            handle.cancel()
        }
        if handle.wasCancelled || Task.isCancelled { throw CancellationError() }

        guard output.ok, let data = output.out.data(using: .utf8), !data.isEmpty else {
            let message = output.err.trimmingCharacters(in: .whitespacesAndNewlines)
            throw message.isEmpty ? Failure.offline : Failure.failed(message)
        }
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        do {
            return try decoder.decode(Report.self, from: data)
        } catch {
            throw Failure.failed("Réponse inattendue de networkQuality.")
        }
    }
}

/// Processus annulable sans course entre le lancement et l'annulation.
private final class ProcessHandle: @unchecked Sendable {
    private let process = Process()
    private let lock = NSLock()
    private var cancelled = false

    init(path: String, args: [String]) {
        process.executableURL = URL(fileURLWithPath: path)
        process.arguments = args
        process.standardInput = FileHandle.nullDevice
    }

    var wasCancelled: Bool {
        lock.lock(); defer { lock.unlock() }
        return cancelled
    }

    func cancel() {
        lock.lock()
        cancelled = true
        let running = process.isRunning
        lock.unlock()
        if running { process.terminate() }
    }

    func runToEnd() throws -> Shell.Result {
        let outPipe = Pipe(), errPipe = Pipe()
        process.standardOutput = outPipe
        process.standardError = errPipe
        lock.lock()
        if cancelled { lock.unlock(); throw CancellationError() }
        do { try process.run() } catch { lock.unlock(); throw error }
        lock.unlock()

        var errData = Data()
        let group = DispatchGroup()
        group.enter()
        DispatchQueue.global().async { errData = errPipe.fileHandleForReading.readDataToEndOfFile(); group.leave() }
        let outData = outPipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        group.wait()
        return Shell.Result(status: process.terminationStatus,
                            out: String(decoding: outData, as: UTF8.self),
                            err: String(decoding: errData, as: UTF8.self))
    }
}

// MARK: - Modèle

@Observable @MainActor
final class SpeedTestModel {
    enum Phase: Equatable {
        case idle, connecting, download, upload
        case failed(String)
    }

    /// Durée maximale imposée à `networkQuality`.
    static let maxDuration = 25
    static let historyLimit = 20
    private static let historyKey = "speedTestHistory"

    var phase: Phase = .idle
    /// Débits mesurés en direct sur les interfaces, en bits par seconde.
    var liveDown: Double = 0
    var liveUp: Double = 0
    var downSamples: [Double] = []
    var upSamples: [Double] = []
    var elapsed: TimeInterval = 0
    var history: [SpeedTestResult] = [] {
        didSet { save() }
    }

    var isRunning: Bool {
        switch phase {
        case .connecting, .download, .upload: true
        default: false
        }
    }

    var last: SpeedTestResult? { history.first }

    var progress: Double { min(elapsed / Double(Self.maxDuration), 0.98) }

    @ObservationIgnored private var task: Task<Void, Never>?
    @ObservationIgnored private var sampler: Task<Void, Never>?
    @ObservationIgnored private var previousCounters: [String: (UInt32, UInt32)] = [:]
    @ObservationIgnored private var previousSample = Date()

    init() {
        if let data = UserDefaults.standard.data(forKey: Self.historyKey),
           let saved = try? JSONDecoder().decode([SpeedTestResult].self, from: data) {
            history = saved
        }
    }

    func start() {
        guard !isRunning else { return }
        phase = .connecting
        liveDown = 0; liveUp = 0
        downSamples = []; upSamples = []
        elapsed = 0
        previousCounters = Probe.interfaceCounters().counters
        previousSample = Date()
        let started = Date()

        sampler = Task { @MainActor [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(500))
                guard let self, !Task.isCancelled else { return }
                self.sample(since: started)
            }
        }

        task = Task { @MainActor [weak self] in
            do {
                let report = try await NetworkQuality.run(maxSeconds: Self.maxDuration)
                try self?.finish(report)
            } catch is CancellationError {
                self?.phase = .idle
            } catch {
                self?.phase = .failed(error.localizedDescription)
            }
            self?.sampler?.cancel()
            self?.liveDown = 0
            self?.liveUp = 0
        }
    }

    func cancel() {
        task?.cancel()
    }

    func remove(_ result: SpeedTestResult) {
        history.removeAll { $0.id == result.id }
    }

    func clearHistory() {
        history = []
    }

    // MARK: Interne

    private func sample(since started: Date) {
        let now = Date()
        let dt = max(now.timeIntervalSince(previousSample), 0.1)
        previousSample = now
        let counters = Probe.interfaceCounters().counters
        var down: UInt64 = 0, up: UInt64 = 0
        for (name, value) in counters {
            guard let before = previousCounters[name] else { continue }
            down += UInt64(value.0 &- before.0)
            up += UInt64(value.1 &- before.1)
        }
        previousCounters = counters

        // Lissage léger : les compteurs bougent par à-coups.
        liveDown = liveDown * 0.4 + Double(down) * 8 / dt * 0.6
        liveUp = liveUp * 0.4 + Double(up) * 8 / dt * 0.6
        downSamples.append(liveDown)
        upSamples.append(liveUp)
        elapsed = now.timeIntervalSince(started)

        // Le test séquentiel enchaîne latence, téléchargement puis envoi : on suit la direction dominante.
        let threshold = 1_000_000.0
        switch phase {
        case .connecting where liveDown > threshold && liveDown > liveUp: phase = .download
        case .connecting where liveUp > threshold: phase = .upload
        case .download where liveUp > threshold && liveUp > liveDown: phase = .upload
        default: break
        }
    }

    private func finish(_ report: NetworkQuality.Report) throws {
        guard let down = report.dlThroughput, down > 0 else { throw NetworkQuality.Failure.offline }
        let kind: String = {
            let types = report.other?.interfaceType ?? [:]
            guard let dominant = types.max(by: { $0.value < $1.value })?.key else { return report.interfaceName ?? "—" }
            switch dominant {
            case "wifi": return "Wi-Fi"
            case "wiredEthernet": return "Ethernet"
            case "cellular": return "Cellulaire"
            case "loopback": return "Local"
            default: return report.interfaceName ?? dominant
            }
        }()
        let result = SpeedTestResult(
            date: Date(),
            download: down,
            upload: report.ulThroughput ?? 0,
            idleLatency: report.baseRtt,
            downloadRPM: report.dlResponsiveness,
            uploadRPM: report.ulResponsiveness,
            interface: kind,
            server: report.testEndpoint,
            bytesTransferred: (report.dlBytesTransferred ?? 0) + (report.ulBytesTransferred ?? 0)
        )
        history = Array(([result] + history).prefix(Self.historyLimit))
        phase = .idle
    }

    private func save() {
        guard let data = try? JSONEncoder().encode(history) else { return }
        UserDefaults.standard.set(data, forKey: Self.historyKey)
    }
}

// MARK: - Formatage

extension Fmt {
    private static let fr = Locale(identifier: "fr_FR")

    /// Débit découpé en valeur et unité, pour les gros chiffres de l'interface.
    static func bitrateParts(_ bitsPerSecond: Double) -> (value: String, unit: String) {
        let mbps = max(0, bitsPerSecond) / 1_000_000
        if mbps >= 1000 {
            return ((mbps / 1000).formatted(.number.precision(.fractionLength(2)).locale(fr)), "Gb/s")
        }
        let digits = mbps >= 100 ? 0 : 1
        return (mbps.formatted(.number.precision(.fractionLength(digits)).locale(fr)), "Mb/s")
    }

    static func bitrate(_ bitsPerSecond: Double) -> String {
        let p = bitrateParts(bitsPerSecond)
        return "\(p.value) \(p.unit)"
    }

    static func milliseconds(_ ms: Double) -> String {
        "\(Int(ms.rounded())) ms"
    }

    /// Place un débit sur une échelle logarithmique de 1 Mb/s à 1 Gb/s, pour les jauges.
    static func speedFraction(_ bitsPerSecond: Double) -> Double {
        let mbps = max(0, bitsPerSecond) / 1_000_000
        return min(1, log10(mbps + 1) / log10(1001))
    }
}
