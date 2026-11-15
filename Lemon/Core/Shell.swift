import Foundation

/// Lance des commandes système sans bloquer l'interface.
enum Shell {
    struct Result {
        var status: Int32
        var out: String
        var err: String
        var ok: Bool { status == 0 }
    }

    static func run(_ path: String, _ args: [String] = [], timeout: TimeInterval = 120) async -> Result {
        await withCheckedContinuation { cont in
            DispatchQueue.global(qos: .userInitiated).async {
                cont.resume(returning: runSync(path, args, timeout: timeout))
            }
        }
    }

    static func runSync(_ path: String, _ args: [String] = [], timeout: TimeInterval = 120) -> Result {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: path)
        process.arguments = args
        let outPipe = Pipe(), errPipe = Pipe()
        process.standardOutput = outPipe
        process.standardError = errPipe
        process.standardInput = FileHandle.nullDevice
        do { try process.run() } catch {
            return Result(status: -1, out: "", err: error.localizedDescription)
        }
        // Lecture en parallèle pour éviter un blocage si la sortie dépasse le tampon du pipe.
        var outData = Data(), errData = Data()
        let group = DispatchGroup()
        group.enter()
        DispatchQueue.global().async { outData = outPipe.fileHandleForReading.readDataToEndOfFile(); group.leave() }
        group.enter()
        DispatchQueue.global().async { errData = errPipe.fileHandleForReading.readDataToEndOfFile(); group.leave() }
        let killer = DispatchWorkItem { if process.isRunning { process.terminate() } }
        DispatchQueue.global().asyncAfter(deadline: .now() + timeout, execute: killer)
        process.waitUntilExit()
        killer.cancel()
        group.wait()
        return Result(status: process.terminationStatus,
                      out: String(decoding: outData, as: UTF8.self),
                      err: String(decoding: errData, as: UTF8.self))
    }

    /// Exécute un script shell avec les droits administrateur (fenêtre d'authentification macOS).
    static func admin(_ script: String) async -> Result {
        let escaped = script
            .replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "\"", with: "\\\"")
        let apple = "do shell script \"\(escaped)\" with administrator privileges without altering line endings"
        return await run("/usr/bin/osascript", ["-e", apple], timeout: 900)
    }

    static func userCancelled(_ result: Result) -> Bool {
        result.err.contains("-128") || result.err.localizedCaseInsensitiveContains("canceled")
    }

    /// Protège un argument pour /bin/sh.
    static func quote(_ s: String) -> String {
        "'" + s.replacingOccurrences(of: "'", with: "'\\''") + "'"
    }
}

enum Sysctl {
    static func int(_ name: String) -> Int64? {
        var size = 0
        guard sysctlbyname(name, nil, &size, nil, 0) == 0, size > 0 else { return nil }
        switch size {
        case 4:
            var v: Int32 = 0
            return sysctlbyname(name, &v, &size, nil, 0) == 0 ? Int64(v) : nil
        default:
            var v: Int64 = 0
            size = 8
            return sysctlbyname(name, &v, &size, nil, 0) == 0 ? v : nil
        }
    }

    static func string(_ name: String) -> String? {
        var size = 0
        guard sysctlbyname(name, nil, &size, nil, 0) == 0, size > 0 else { return nil }
        var buffer = [CChar](repeating: 0, count: size)
        guard sysctlbyname(name, &buffer, &size, nil, 0) == 0 else { return nil }
        return String(cString: buffer)
    }
}
