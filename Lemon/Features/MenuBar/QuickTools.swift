import AppKit
import SwiftUI
import IOKit.pwr_mgt
import Observation

/// Garde l'écran allumé (assertion IOKit), avec ou sans minuterie.
@Observable @MainActor
final class KeepAwake {
    static let shared = KeepAwake()

    var isActive = false
    var endDate: Date?

    @ObservationIgnored private var assertion: IOPMAssertionID = 0
    @ObservationIgnored private var timer: Task<Void, Never>?

    func start(minutes: Int?) {
        stop()
        let reason = "Lemon keep-awake" as CFString
        let result = IOPMAssertionCreateWithName(kIOPMAssertionTypePreventUserIdleDisplaySleep as CFString,
                                                 IOPMAssertionLevel(kIOPMAssertionLevelOn), reason, &assertion)
        guard result == kIOReturnSuccess else { return }
        isActive = true
        if let minutes {
            endDate = Date().addingTimeInterval(TimeInterval(minutes * 60))
            timer = Task { [weak self] in
                try? await Task.sleep(for: .seconds(minutes * 60))
                if !Task.isCancelled { self?.stop() }
            }
        }
    }

    func stop() {
        timer?.cancel()
        timer = nil
        if assertion != 0 { IOPMAssertionRelease(assertion); assertion = 0 }
        isActive = false
        endDate = nil
    }
}

/// Écran noir plein écran pour essuyer l'écran sans déclencher de clic.
@MainActor
final class CleanScreenController {
    static let shared = CleanScreenController()
    private var windows: [NSWindow] = []
    private var monitor: Any?
    private var escapeDown: Date?
    private var autoExit: Task<Void, Never>?

    var isActive: Bool { !windows.isEmpty }

    func start(seconds: Int) {
        guard windows.isEmpty else { return }
        let end = Date().addingTimeInterval(TimeInterval(seconds))
        for (index, screen) in NSScreen.screens.enumerated() {
            let window = KeyWindow(contentRect: screen.frame, styleMask: .borderless, backing: .buffered, defer: false)
            window.level = .screenSaver
            window.backgroundColor = .black
            window.isOpaque = true
            window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]
            window.isReleasedWhenClosed = false
            window.contentView = NSHostingView(rootView: CleanScreenOverlay(end: end, showsHint: index == 0) { [weak self] in self?.stop() })
            window.setFrame(screen.frame, display: true)
            window.makeKeyAndOrderFront(nil)
            windows.append(window)
        }
        NSApp.activate(ignoringOtherApps: true)
        NSCursor.hide()
        monitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown, .keyUp, .flagsChanged, .scrollWheel,
                                                             .leftMouseDown, .rightMouseDown, .otherMouseDown]) { [weak self] event in
            self?.handle(event)
            return nil
        }
        autoExit = Task { [weak self] in
            try? await Task.sleep(for: .seconds(seconds))
            if !Task.isCancelled { self?.stop() }
        }
    }

    private func handle(_ event: NSEvent) {
        guard event.keyCode == 53 else { return }
        if event.type == .keyDown, !event.isARepeat {
            escapeDown = Date()
            Task { [weak self] in
                try? await Task.sleep(for: .seconds(1.2))
                if let down = self?.escapeDown, Date().timeIntervalSince(down) >= 1.1 { self?.stop() }
            }
        } else if event.type == .keyUp {
            escapeDown = nil
        }
    }

    func stop() {
        autoExit?.cancel()
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
        windows.forEach { $0.orderOut(nil) }
        windows = []
        NSCursor.unhide()
    }

    private final class KeyWindow: NSWindow {
        override var canBecomeKey: Bool { true }
        override var canBecomeMain: Bool { true }
    }
}

private struct CleanScreenOverlay: View {
    let end: Date
    let showsHint: Bool
    let onExit: () -> Void

    var body: some View {
        ZStack(alignment: .bottom) {
            Color.black
            if showsHint {
                TimelineView(.periodic(from: .now, by: 1)) { context in
                    let left = max(0, Int(end.timeIntervalSince(context.date)))
                    HStack(spacing: 10) {
                        WedgesShape(segments: 8, progress: 1).fill(Color(hex: 0xFFD43B).opacity(0.5)).frame(width: 14, height: 14)
                        Text("Essuyage de l'écran · sortie dans \(left / 60):\(String(format: "%02d", left % 60)) · maintenez Échap pour quitter")
                            .font(.rounded(12, .medium))
                    }
                    .foregroundStyle(.white.opacity(0.35))
                    .padding(.bottom, 30)
                }
            }
        }
        .ignoresSafeArea()
        .onLongPressGesture(minimumDuration: 1.5) { onExit() }
    }
}

enum Ejector {
    static func externalVolumes() -> [URL] {
        let keys: [URLResourceKey] = [.volumeIsEjectableKey, .volumeIsRemovableKey, .volumeIsInternalKey, .volumeIsRootFileSystemKey]
        let volumes = FileManager.default.mountedVolumeURLs(includingResourceValuesForKeys: keys, options: [.skipHiddenVolumes]) ?? []
        return volumes.filter { url in
            guard url.path.hasPrefix("/Volumes/"), let v = try? url.resourceValues(forKeys: Set(keys)) else { return false }
            return v.volumeIsRootFileSystem != true && (v.volumeIsEjectable == true || v.volumeIsRemovable == true || v.volumeIsInternal == false)
        }
    }

    /// Renvoie les volumes qui n'ont pas pu être éjectés.
    static func ejectAll() async -> [String] {
        let volumes = externalVolumes()
        return await Task.detached {
            var failed: [String] = []
            for url in volumes {
                do { try NSWorkspace.shared.unmountAndEjectDevice(at: url) } catch { failed.append(url.lastPathComponent) }
            }
            return failed
        }.value
    }
}
