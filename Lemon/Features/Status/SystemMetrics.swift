import Foundation
import Darwin
import IOKit
import IOKit.ps
import CoreWLAN
import SystemConfiguration

struct MemorySnapshot {
    var total: Int64 = Int64(ProcessInfo.processInfo.physicalMemory)
    var app: Int64 = 0
    var wired: Int64 = 0
    var compressed: Int64 = 0
    var cached: Int64 = 0
    var swapUsed: Int64 = 0
    var swapTotal: Int64 = 0
    /// 1 normale, 2 avertissement, 4 critique.
    var pressureLevel: Int = 1

    var used: Int64 { app + wired + compressed }
    var usedFraction: Double { total > 0 ? Double(used) / Double(total) : 0 }

    var pressureLabel: String {
        switch pressureLevel {
        case 4: "Critique"
        case 2: "Élevée"
        default: "Normale"
        }
    }
}

struct DiskSnapshot {
    var name = "Macintosh HD"
    var total: Int64 = 0
    var available: Int64 = 0
    var used: Int64 { max(0, total - available) }
    var usedFraction: Double { total > 0 ? Double(used) / Double(total) : 0 }
}

struct NetworkSnapshot {
    var downRate: Double = 0
    var upRate: Double = 0
    var interface = "—"
    var kind = "Réseau"
    var localIP = "—"
}

struct BatterySnapshot {
    var level: Double = 0
    var isCharging = false
    var onAC = false
    var minutesRemaining: Int?
    var cycleCount: Int?
    var health: Double?
    var temperature: Double?
    var condition: String?
}

struct MachineInfo {
    let model: String
    let chip: String
    let cores: Int
    let performanceCores: Int?
    let efficiencyCores: Int?
    let memory: Int64
    let osVersion: String
    let hostName: String

    static let current: MachineInfo = {
        let v = ProcessInfo.processInfo.operatingSystemVersion
        return MachineInfo(
            model: Sysctl.string("hw.model") ?? "Mac",
            chip: Sysctl.string("machdep.cpu.brand_string") ?? "Apple Silicon",
            cores: ProcessInfo.processInfo.processorCount,
            performanceCores: Sysctl.int("hw.perflevel0.physicalcpu").map(Int.init),
            efficiencyCores: Sysctl.int("hw.perflevel1.physicalcpu").map(Int.init),
            memory: Int64(ProcessInfo.processInfo.physicalMemory),
            osVersion: "macOS \(v.majorVersion).\(v.minorVersion)" + (v.patchVersion > 0 ? ".\(v.patchVersion)" : ""),
            hostName: (SCDynamicStoreCopyComputerName(nil, nil) as String?) ?? ProcessInfo.processInfo.hostName)
    }()
}

/// Lectures bas niveau, sans état partagé.
enum Probe {
    // MARK: CPU

    typealias CoreTicks = [UInt32]

    static func cpuTicks() -> [CoreTicks] {
        var count: mach_msg_type_number_t = 0
        var info: processor_info_array_t?
        var cpus: natural_t = 0
        guard host_processor_info(mach_host_self(), PROCESSOR_CPU_LOAD_INFO, &cpus, &info, &count) == KERN_SUCCESS,
              let info else { return [] }
        defer {
            vm_deallocate(mach_task_self_, vm_address_t(bitPattern: info), vm_size_t(Int(count) * MemoryLayout<integer_t>.stride))
        }
        var result: [CoreTicks] = []
        for i in 0..<Int(cpus) {
            let base = Int(CPU_STATE_MAX) * i
            result.append([
                UInt32(bitPattern: info[base + Int(CPU_STATE_USER)]),
                UInt32(bitPattern: info[base + Int(CPU_STATE_SYSTEM)]),
                UInt32(bitPattern: info[base + Int(CPU_STATE_IDLE)]),
                UInt32(bitPattern: info[base + Int(CPU_STATE_NICE)]),
            ])
        }
        return result
    }

    // MARK: Mémoire

    static func memory() -> MemorySnapshot {
        var snap = MemorySnapshot()
        var stats = vm_statistics64()
        var count = mach_msg_type_number_t(MemoryLayout<vm_statistics64>.stride / MemoryLayout<integer_t>.stride)
        let kr = withUnsafeMutablePointer(to: &stats) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                host_statistics64(mach_host_self(), HOST_VM_INFO64, $0, &count)
            }
        }
        if kr == KERN_SUCCESS {
            let page = Int64(getpagesize())
            let internalPages = Int64(stats.internal_page_count), purgeable = Int64(stats.purgeable_count)
            snap.app = max(0, internalPages - purgeable) * page
            snap.wired = Int64(stats.wire_count) * page
            snap.compressed = Int64(stats.compressor_page_count) * page
            snap.cached = (Int64(stats.external_page_count) + purgeable) * page
        }
        var swap = xsw_usage()
        var size = MemoryLayout<xsw_usage>.size
        if sysctlbyname("vm.swapusage", &swap, &size, nil, 0) == 0 {
            snap.swapUsed = Int64(swap.xsu_used)
            snap.swapTotal = Int64(swap.xsu_total)
        }
        snap.pressureLevel = Int(Sysctl.int("kern.memorystatus_vm_pressure_level") ?? 1)
        return snap
    }

    // MARK: Disque

    static func disk() -> DiskSnapshot {
        let url = URL(fileURLWithPath: "/")
        guard let v = try? url.resourceValues(forKeys: [.volumeTotalCapacityKey, .volumeAvailableCapacityForImportantUsageKey,
                                                       .volumeAvailableCapacityKey, .volumeLocalizedNameKey]) else {
            return DiskSnapshot()
        }
        let available = v.volumeAvailableCapacityForImportantUsage ?? Int64(v.volumeAvailableCapacity ?? 0)
        return DiskSnapshot(name: v.volumeLocalizedName ?? "Macintosh HD",
                            total: Int64(v.volumeTotalCapacity ?? 0),
                            available: available)
    }

    // MARK: Réseau

    /// Octets reçus / envoyés par interface physique (compteurs 32 bits).
    static func interfaceCounters() -> (counters: [String: (UInt32, UInt32)], ip: String?, iface: String?) {
        var counters: [String: (UInt32, UInt32)] = [:]
        var ip: String?
        var ipIface: String?
        var ifaddr: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&ifaddr) == 0, let first = ifaddr else { return ([:], nil, nil) }
        defer { freeifaddrs(ifaddr) }
        var cursor: UnsafeMutablePointer<ifaddrs>? = first
        while let ifa = cursor {
            defer { cursor = ifa.pointee.ifa_next }
            let name = String(cString: ifa.pointee.ifa_name)
            guard name.hasPrefix("en"), let addr = ifa.pointee.ifa_addr else { continue }
            let family = Int32(addr.pointee.sa_family)
            if family == AF_LINK, let data = ifa.pointee.ifa_data {
                let d = data.assumingMemoryBound(to: if_data.self).pointee
                counters[name] = (d.ifi_ibytes, d.ifi_obytes)
            } else if family == AF_INET, ip == nil, (ifa.pointee.ifa_flags & UInt32(IFF_UP)) != 0 {
                var host = [CChar](repeating: 0, count: Int(NI_MAXHOST))
                if getnameinfo(addr, socklen_t(addr.pointee.sa_len), &host, socklen_t(host.count), nil, 0, NI_NUMERICHOST) == 0 {
                    ip = String(cString: host)
                    ipIface = name
                }
            }
        }
        return (counters, ip, ipIface)
    }

    static var wifiInterfaceName: String? { CWWiFiClient.shared().interface()?.interfaceName }

    // MARK: Batterie

    static func battery() -> BatterySnapshot? {
        guard let info = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let list = IOPSCopyPowerSourcesList(info)?.takeRetainedValue() as? [CFTypeRef] else { return nil }
        var snap: BatterySnapshot?
        for source in list {
            guard let desc = IOPSGetPowerSourceDescription(info, source)?.takeUnretainedValue() as? [String: Any],
                  desc[kIOPSTypeKey] as? String == kIOPSInternalBatteryType else { continue }
            var s = BatterySnapshot()
            let current = desc[kIOPSCurrentCapacityKey] as? Int ?? 0
            let max = desc[kIOPSMaxCapacityKey] as? Int ?? 100
            s.level = max > 0 ? Double(current) / Double(max) : 0
            s.isCharging = desc[kIOPSIsChargingKey] as? Bool ?? false
            s.onAC = (desc[kIOPSPowerSourceStateKey] as? String) == kIOPSACPowerValue
            if let t = desc[kIOPSTimeToEmptyKey] as? Int, t > 0, !s.onAC { s.minutesRemaining = t }
            if let t = desc[kIOPSTimeToFullChargeKey] as? Int, t > 0, s.isCharging { s.minutesRemaining = t }
            s.condition = desc["BatteryHealth"] as? String
            snap = s
        }
        guard var result = snap else { return nil }
        if let props = registryProperties("AppleSmartBattery") {
            // Selon la version de macOS, les capacités sont à la racine ou dans « BatteryData ».
            let data = props["BatteryData"] as? [String: Any] ?? [:]
            func value(_ key: String) -> Int? { (props[key] as? Int) ?? (data[key] as? Int) }
            result.cycleCount = value("CycleCount")
            let design = value("DesignCapacity")
            let rawMax = value("AppleRawMaxCapacity") ?? value("NominalChargeCapacity")
            if let design, let rawMax, design > 0 { result.health = min(1, Double(rawMax) / Double(design)) }
            if let t = value("Temperature") ?? value("VirtualTemperature"), t > 0 { result.temperature = Double(t) / 100 }
        }
        return result
    }

    // MARK: GPU

    static func gpuUtilization() -> Double? {
        var iterator: io_iterator_t = 0
        guard IOServiceGetMatchingServices(kIOMainPortDefault, IOServiceMatching("IOAccelerator"), &iterator) == KERN_SUCCESS else {
            return nil
        }
        defer { IOObjectRelease(iterator) }
        var best: Double?
        while case let entry = IOIteratorNext(iterator), entry != 0 {
            defer { IOObjectRelease(entry) }
            var props: Unmanaged<CFMutableDictionary>?
            guard IORegistryEntryCreateCFProperties(entry, &props, kCFAllocatorDefault, 0) == KERN_SUCCESS,
                  let dict = props?.takeRetainedValue() as? [String: Any],
                  let perf = dict["PerformanceStatistics"] as? [String: Any],
                  let util = perf["Device Utilization %"] as? Int else { continue }
            best = max(best ?? 0, Double(util) / 100)
        }
        return best
    }

    static func registryProperties(_ serviceName: String) -> [String: Any]? {
        let service = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching(serviceName))
        guard service != 0 else { return nil }
        defer { IOObjectRelease(service) }
        var props: Unmanaged<CFMutableDictionary>?
        guard IORegistryEntryCreateCFProperties(service, &props, kCFAllocatorDefault, 0) == KERN_SUCCESS else { return nil }
        return props?.takeRetainedValue() as? [String: Any]
    }

    // MARK: Système

    /// Date du dernier démarrage (`kern.boottime`, microsecondes comprises).
    static func bootDate() -> Date? {
        var boot = timeval()
        var size = MemoryLayout<timeval>.size
        var mib: [Int32] = [CTL_KERN, KERN_BOOTTIME]
        guard sysctl(&mib, 2, &boot, &size, nil, 0) == 0, boot.tv_sec > 0 else { return nil }
        return Date(timeIntervalSince1970: TimeInterval(boot.tv_sec) + TimeInterval(boot.tv_usec) / 1_000_000)
    }

    /// Temps écoulé depuis le démarrage, veille comprise (horloge monotone, insensible aux changements d'heure).
    static func uptime() -> TimeInterval {
        TimeInterval(clock_gettime_nsec_np(CLOCK_MONOTONIC_RAW)) / 1_000_000_000
    }

    /// Temps réellement passé éveillé depuis le démarrage : cette horloge s'arrête pendant la veille.
    static func awakeTime() -> TimeInterval {
        TimeInterval(clock_gettime_nsec_np(CLOCK_UPTIME_RAW)) / 1_000_000_000
    }

    static func loadAverage() -> [Double] {
        var loads = [Double](repeating: 0, count: 3)
        return getloadavg(&loads, 3) == 3 ? loads : [0, 0, 0]
    }
}
