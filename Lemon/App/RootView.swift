import SwiftUI

struct RootView: View {
    @Environment(Router.self) private var router
    @Environment(SystemMonitor.self) private var monitor
    @Environment(LemonSettings.self) private var settings

    // Modèles partagés avec la fenêtre Citron : un scan lancé d'un côté se retrouve de l'autre.
    private let clean = LemonModels.shared.clean
    private let apps = LemonModels.shared.apps
    private let optimize = LemonModels.shared.optimize
    private let analyze = LemonModels.shared.analyze
    private let doctor = LemonModels.shared.doctor
    private let speed = LemonModels.shared.speed

    var body: some View {
        HStack(spacing: 0) {
            AgrumeSidebar(badge: badge(for:))
            detail
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(Agrume.paper)
        }
        .background(Agrume.paper)
        .ignoresSafeArea(.container, edges: .top)
        .navigationTitle(router.section.title)
    }

    @ViewBuilder private var detail: some View {
        switch router.section {
        case .clean: CleanView(model: clean, analyze: analyze)
        case .apps: AppsView(model: apps)
        case .optimize: OptimizeView(model: optimize)
        case .analyze: AnalyzeView(model: analyze)
        case .status: StatusView()
        case .speed: SpeedTestView(model: speed)
        case .doctor: DoctorView(model: doctor)
        }
    }

    private func badge(for section: AppSection) -> SidebarBadge? {
        switch section {
        case .clean: clean.phase == .review ? SidebarBadge(Fmt.bytes(clean.totalFound)) : nil
        case .status: SidebarBadge(Fmt.percent(monitor.cpu))
        case .speed: speed.isRunning ? SidebarBadge("…") : speed.last.map { SidebarBadge(Fmt.bitrate($0.download)) }
        case .doctor: doctor.issues.isEmpty ? nil : SidebarBadge("\(doctor.issues.count)", alert: true)
        default: nil
        }
    }
}

/// Modèles des écrans, communs aux fenêtres classique et Citron.
@MainActor
final class LemonModels {
    static let shared = LemonModels()
    let clean = CleanModel()
    let apps = AppsModel()
    let optimize = OptimizeModel()
    let analyze = AnalyzeModel()
    let doctor = DoctorModel()
    let speed = SpeedTestModel()
}

struct SidebarBadge {
    let text: String
    var alert = false
    init(_ text: String, alert: Bool = false) { self.text = text; self.alert = alert }
}

// MARK: - Barre latérale Agrume

/// Référence : « Composant · barre latérale Agrume ». 200 pt, filet à droite,
/// logo « lemon. », point jaune sur l'élément actif, devise en pied.
private struct AgrumeSidebar: View {
    @Environment(Router.self) private var router
    let badge: (AppSection) -> SidebarBadge?

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            // Les feux de la fenêtre occupent les 30 premiers points (titre masqué).
            Wordmark()
                .padding(.top, 60)
                .padding(.bottom, 28)
            VStack(alignment: .leading, spacing: 4) {
                ForEach(AppSection.allCases) { section in
                    SidebarItem(section: section,
                                isActive: router.section == section,
                                badge: badge(section)) { router.section = section }
                }
            }
            Spacer(minLength: 16)
            Text("Pressé, propre, rapide.")
                .font(.ui(12))
                .foregroundStyle(Agrume.inkMuted)
                .padding(.bottom, 18)
        }
        .padding(.horizontal, 20)
        .frame(width: Agrume.sidebarWidth, alignment: .leading)
        .frame(maxHeight: .infinity, alignment: .top)
        .background(Agrume.paper)
        .overlay(alignment: .trailing) { Agrume.line.frame(width: 1) }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Navigation principale")
    }
}

private struct SidebarItem: View {
    let section: AppSection
    let isActive: Bool
    let badge: SidebarBadge?
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 10) {
                if isActive {
                    Circle().fill(Agrume.juice).frame(width: 8, height: 8)
                }
                Text(section.title)
                    .font(.ui(14, isActive ? .semibold : .regular))
                    .foregroundStyle(isActive || hovering ? Agrume.ink : Agrume.inkSoft)
                    .lineLimit(1)
                Spacer(minLength: 4)
                if let badge {
                    Text(badge.text)
                        .font(.ui(12, .semibold))
                        .monospacedDigit()
                        .foregroundStyle(badge.alert ? Agrume.amber : Agrume.inkMuted)
                        .lineLimit(1)
                }
            }
            .padding(.leading, isActive ? 0 : 18)
            .frame(height: 36)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .accessibilityAddTraits(isActive ? .isSelected : [])
        .accessibilityValue(badge?.text ?? "")
    }
}
