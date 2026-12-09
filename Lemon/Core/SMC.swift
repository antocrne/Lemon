import Foundation
import IOKit

/// Accès bas niveau au SMC (System Management Controller), partagé entre l'app et l'assistant ventilateurs.
/// La lecture fonctionne sans droits particuliers ; l'écriture exige root (assistant `FanHelper`).
final class SMC {
    // Structure attendue par AppleSMC (80 octets, alignement C reproduit à la main).
    private struct Version { var major: UInt8 = 0, minor: UInt8 = 0, build: UInt8 = 0, reserved: UInt8 = 0; var release: UInt16 = 0 }
    private struct PowerLimit { var version: UInt16 = 0, length: UInt16 = 0; var cpu: UInt32 = 0, gpu: UInt32 = 0, mem: UInt32 = 0 }
    private struct KeyInfo { var dataSize: UInt32 = 0, dataType: UInt32 = 0; var attributes: UInt8 = 0, pad0: UInt8 = 0, pad1: UInt8 = 0, pad2: UInt8 = 0 }
    private typealias Bytes = (UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8,
                               UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8)
    private struct Packet {
        var key: UInt32 = 0
        var version = Version()
        var limit = PowerLimit()
        var info = KeyInfo()
        var result: UInt8 = 0, status: UInt8 = 0, command: UInt8 = 0
        var data32: UInt32 = 0
        var bytes: Bytes = (0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0)
    }

    private enum Command: UInt8 { case read = 5, write = 6, keyAtIndex = 8, keyInfo = 9 }

    struct Value {
        let type: String
        let bytes: [UInt8]

        /// Décode les formats numériques utilisés par les ventilateurs (Apple Silicon : flt, Intel : fpe2).
        var number: Double? {
            switch type {
            case "flt " where bytes.count == 4:
                return Double(bytes.withUnsafeBytes { $0.loadUnaligned(as: Float.self) })
            case "sp78" where bytes.count == 2:
                return Double(Int16(bitPattern: UInt16(bytes[0]) << 8 | UInt16(bytes[1]))) / 256
            case "fpe2" where bytes.count == 2:
                return Double(UInt16(bytes[0]) << 8 | UInt16(bytes[1])) / 4
            case "ui8 ", "ui16", "ui32":
                return Double(bytes.reduce(UInt64(0)) { $0 << 8 | UInt64($1) })
            default:
                return nil
            }
        }
    }

    static let shared = SMC()

    private var connection: io_connect_t = 0
    private let lock = NSLock()

    init?() {
        let service = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("AppleSMC"))
        guard service != 0 else { return nil }
        defer { IOObjectRelease(service) }
        guard IOServiceOpen(service, mach_task_self_, 0, &connection) == kIOReturnSuccess else { return nil }
    }

    deinit { IOServiceClose(connection) }

    private static func code(_ key: String) -> UInt32 {
        key.utf8.prefix(4).reduce(0) { $0 << 8 | UInt32($1) }
    }

    private static func name(_ code: UInt32) -> String {
        String(bytes: [24, 16, 8, 0].map { UInt8(truncatingIfNeeded: code >> $0) }, encoding: .ascii) ?? "????"
    }

    private func call(_ input: Packet) -> (kern_return_t, Packet) {
        var input = input
        var output = Packet()
        var size = MemoryLayout<Packet>.stride
        let kr = IOConnectCallStructMethod(connection, 2, &input, MemoryLayout<Packet>.stride, &output, &size)
        return (kr, output)
    }

    private func info(_ key: String) -> KeyInfo? {
        var p = Packet()
        p.key = Self.code(key)
        p.command = Command.keyInfo.rawValue
        let (kr, out) = call(p)
        return kr == kIOReturnSuccess && out.result == 0 ? out.info : nil
    }

    func exists(_ key: String) -> Bool {
        lock.withLock { info(key) != nil }
    }

    func read(_ key: String) -> Value? {
        lock.withLock {
            guard let info = info(key) else { return nil }
            var p = Packet()
            p.key = Self.code(key)
            p.info.dataSize = info.dataSize
            p.command = Command.read.rawValue
            let (kr, out) = call(p)
            guard kr == kIOReturnSuccess, out.result == 0 else { return nil }
            let bytes = withUnsafeBytes(of: out.bytes) { Array($0.prefix(Int(min(info.dataSize, 32)))) }
            return Value(type: Self.name(info.dataType), bytes: bytes)
        }
    }

    func number(_ key: String) -> Double? { read(key)?.number }

    /// Toutes les clés exposées par le SMC (plusieurs milliers : à mettre en cache).
    func allKeys() -> [String] {
        guard let count = read("#KEY")?.bytes.reduce(0, { $0 << 8 | Int($1) }), count > 0 else { return [] }
        return lock.withLock {
            (0..<count).compactMap { index -> String? in
                var p = Packet()
                p.command = Command.keyAtIndex.rawValue
                p.data32 = UInt32(index)
                let (kr, out) = call(p)
                return kr == kIOReturnSuccess && out.result == 0 ? Self.name(out.key) : nil
            }
        }
    }

    /// Écrit une valeur numérique dans le format natif de la clé. Exige root.
    @discardableResult
    func write(_ key: String, _ value: Double) -> Bool {
        lock.withLock {
            guard let info = info(key) else { return false }
            let type = Self.name(info.dataType)
            var raw: [UInt8]
            switch type {
            case "flt ":
                raw = withUnsafeBytes(of: Float(value)) { Array($0) }
            case "fpe2":
                let v = UInt16(clamping: Int((value * 4).rounded()))
                raw = [UInt8(v >> 8), UInt8(v & 0xFF)]
            case "ui8 ":
                raw = [UInt8(clamping: Int(value))]
            case "ui16":
                let v = UInt16(clamping: Int(value))
                raw = [UInt8(v >> 8), UInt8(v & 0xFF)]
            default:
                return false
            }
            guard raw.count == Int(info.dataSize) else { return false }
            var p = Packet()
            p.key = Self.code(key)
            p.info.dataSize = info.dataSize
            p.command = Command.write.rawValue
            withUnsafeMutableBytes(of: &p.bytes) { buffer in
                for (i, b) in raw.enumerated() { buffer[i] = b }
            }
            let (kr, out) = call(p)
            return kr == kIOReturnSuccess && out.result == 0
        }
    }
}

// MARK: - Ventilateurs

struct FanReading: Identifiable, Equatable {
    let id: Int
    var actual: Double
    var minimum: Double
    var maximum: Double
    var target: Double?
    var forced: Bool

    /// Position de la vitesse actuelle dans la plage du ventilateur (0 à l'arrêt).
    var fraction: Double {
        guard maximum > 0 else { return 0 }
        return min(1, max(0, actual / maximum))
    }
}

extension SMC {
    var fanCount: Int { Int(number("FNum") ?? 0) }

    func fans() -> [FanReading] {
        (0..<fanCount).compactMap { i in
            guard let max = number("F\(i)Mx"), max > 0 else { return nil }
            return FanReading(id: i,
                              actual: number("F\(i)Ac") ?? 0,
                              minimum: number("F\(i)Mn") ?? 0,
                              maximum: max,
                              target: number("F\(i)Tg"),
                              forced: fanIsForced(i))
        }
    }

    /// Selon la génération : `F0Md` (Apple Silicon), `F0md` (puces récentes) ou masque `FS! ` (Intel).
    func modeKey(for fan: Int) -> String? {
        for key in ["F\(fan)Md", "F\(fan)md"] where exists(key) { return key }
        return nil
    }

    func fanIsForced(_ fan: Int) -> Bool {
        if let key = modeKey(for: fan) { return (number(key) ?? 0) != 0 }
        if let mask = number("FS! ") { return (Int(mask) >> fan) & 1 == 1 }
        return false
    }
}

// MARK: - Températures

struct ThermalSnapshot: Equatable {
    /// Moyenne des cœurs du processeur, en °C.
    var cpu: Double?
    /// Cœur le plus chaud.
    var cpuPeak: Double?
    var gpu: Double?
    var battery: Double?

    var isEmpty: Bool { cpu == nil && gpu == nil && battery == nil }
}

/// Repère une fois pour toutes les capteurs utiles, puis les relit à la demande.
enum ThermalProbe {
    private struct Sensors { var cpu: [String] = [], gpu: [String] = [], battery: [String] = [] }

    private static let sensors: Sensors = {
        guard let smc = SMC.shared else { return Sensors() }
        var found = Sensors()
        let keys = smc.allKeys()
        let flt = Set(keys.filter { $0.hasPrefix("T") && smc.read($0)?.type == "flt " })
        func plausible(_ key: String) -> Bool {
            guard let v = smc.number(key) else { return false }
            return v > 5 && v < 130
        }
        if !flt.isEmpty {
            // Apple Silicon : Tp = cœurs performance, Te = cœurs efficacité, Tg = graphismes.
            found.cpu = flt.filter { ($0.hasPrefix("Tp") || $0.hasPrefix("Te")) && plausible($0) }.sorted()
            found.gpu = flt.filter { $0.hasPrefix("Tg") && plausible($0) }.sorted()
        }
        if found.cpu.isEmpty {
            // Intel : sondes du processeur (die, proximité).
            found.cpu = ["TC0P", "TC0D", "TC0E", "TC0F", "TCXC"].filter { keys.contains($0) && plausible($0) }
        }
        if found.gpu.isEmpty {
            found.gpu = ["TG0P", "TG0D"].filter { keys.contains($0) && plausible($0) }
        }
        found.battery = keys.filter { $0.hasPrefix("TB") && $0.hasSuffix("T") && plausible($0) }.sorted()
        return found
    }()

    static func read() -> ThermalSnapshot {
        guard let smc = SMC.shared else { return ThermalSnapshot() }
        let s = sensors
        func values(_ keys: [String]) -> [Double] {
            keys.compactMap { smc.number($0) }.filter { $0 > 5 && $0 < 130 }
        }
        func average(_ v: [Double]) -> Double? { v.isEmpty ? nil : v.reduce(0, +) / Double(v.count) }
        let cpu = values(s.cpu)
        return ThermalSnapshot(cpu: average(cpu), cpuPeak: cpu.max(),
                               gpu: average(values(s.gpu)), battery: average(values(s.battery)))
    }
}
