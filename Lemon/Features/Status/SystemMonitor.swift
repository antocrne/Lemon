import Foundation
import Observation

/// Échantillonne l'état du Mac toutes les deux secondes, partagé entre la fenêtre et la barre des menus.
@Observable @MainActor
final class SystemMonitor {
    static let shared = SystemMonitor()
    static let historyLength = 60

    var cpu: Double = 0
    var cpuUser: Double = 0
    var cpuSystem: Double = 0
    var perCore: [Double] = []
    var cpuHistory: [Double] = []
    var memory = MemorySnapshot()
    var memoryHistory: [Double] = []
    var disk = DiskSnapshot()
    var network = NetworkSnapshot()
    var downHistory: [Double] = []
    var upHistory: [Double] = []
    var battery: BatterySnapshot?
    var gpu: Double?
    var gpuHistory: [Double] = []
    var uptime: TimeInterval = 0
    var load: [Double] = [0, 0, 0]
    var processes: [ProcessRow] = []
    var thermal = ThermalSnapshot()
    let machine = MachineInfo.current

    @ObservationIgnored private var previousTicks: [Probe.CoreTicks] = []
    @ObservationIgnored private var previousCounters: [String: (UInt32, UInt32)] = [:]
    @ObservationIgnored private var previousSample = Date()
    @ObservationIgnored private var loop: Task<Void, Never>?
    @ObservationIgnored private var processDemand = 0
    @ObservationIgnored private var samplingProcesses = false
    @ObservationIgnored private var wifiName: String? = Probe.wifiInterfaceName
    @ObservationIgnored private var tickCount = 0

    func start() {
        guard loop == nil else { return }
        loop = Task { @MainActor [weak self] in
            while !Task.isCancelled {
                self?.tick()
                try? await Task.sleep(for: .seconds(2))
            }
        }
    }

    /// Les vues qui affichent les processus s'abonnent ici pour ne pas lancer `ps` inutilement.
    func requestProcesses(_ on: Bool) {
        processDemand = max(0, processDemand + (on ? 1 : -1))
        if on { sampleProcesses() }
    }

    private func tick() {
        tickCount += 1
        sampleCPU()
        memory = Probe.memory()
        push(&memoryHistory, memory.usedFraction)
        sampleNetwork()
        gpu = Probe.gpuUtilization()
        if let gpu { push(&gpuHistory, gpu) }
        if tickCount % 5 == 1 {
            // Lectures lentes (volume, IORegistry) hors du fil principal.
            Task { @MainActor [weak self] in
                let (disk, battery) = await Task.detached(priority: .utility) { (Probe.disk(), Probe.battery()) }.value
                self?.disk = disk
                self?.battery = battery
            }
            uptime = Probe.uptime()
        }
        load = Probe.loadAverage()
        FanController.shared.sample()
        Task { @MainActor [weak self] in
            let reading = await Task.detached(priority: .utility) { ThermalProbe.read() }.value
            if self?.thermal != reading { self?.thermal = reading }
        }
        if processDemand > 0 { sampleProcesses() }
    }

    private func push(_ history: inout [Double], _ value: Double) {
        history.append(value)
        if history.count > Self.historyLength { history.removeFirst(history.count - Self.historyLength) }
    }

    private func sampleCPU() {
        let ticks = Probe.cpuTicks()
        defer { previousTicks = ticks }
        guard previousTicks.count == ticks.count, !ticks.isEmpty else { return }
        var cores: [Double] = []
        var user = 0.0, system = 0.0, total = 0.0
        for (now, before) in zip(ticks, previousTicks) {
            let u = Double(now[0] &- before[0]) + Double(now[3] &- before[3])
            let s = Double(now[1] &- before[1])
            let idle = Double(now[2] &- before[2])
            let t = u + s + idle
            cores.append(t > 0 ? (u + s) / t : 0)
            user += u; system += s; total += t
        }
        perCore = cores
        cpuUser = total > 0 ? user / total : 0
        cpuSystem = total > 0 ? system / total : 0
        cpu = cpuUser + cpuSystem
        push(&cpuHistory, cpu)
    }

    private func sampleNetwork() {
        let now = Date()
        let elapsed = max(now.timeIntervalSince(previousSample), 0.5)
        previousSample = now
        let (counters, ip, ipIface) = Probe.interfaceCounters()
        var down: UInt64 = 0, up: UInt64 = 0
        for (name, value) in counters {
            if let before = previousCounters[name] {
                down += UInt64(value.0 &- before.0)
                up += UInt64(value.1 &- before.1)
            }
        }
        let hadBaseline = !previousCounters.isEmpty
        previousCounters = counters
        guard hadBaseline else { return }
        network.downRate = Double(down) / elapsed
        network.upRate = Double(up) / elapsed
        network.localIP = ip ?? "Hors ligne"
        network.interface = ipIface ?? "—"
        network.kind = ipIface == nil ? "Hors ligne" : (ipIface == wifiName ? "Wi-Fi" : "Ethernet")
        push(&downHistory, network.downRate)
        push(&upHistory, network.upRate)
    }

    private func sampleProcesses() {
        guard !samplingProcesses else { return }
        samplingProcesses = true
        Task { @MainActor [weak self] in
            let rows = await Task.detached(priority: .utility) { ProcessSampler.sample() }.value
            self?.processes = rows
            self?.samplingProcesses = false
        }
    }
}
