import SwiftUI

struct RootView: View {
    @Environment(Router.self) private var router
    @Environment(SystemMonitor.self) private var monitor
    @Environment(LemonSettings.self) private var settings

    @State private var clean = CleanModel()
    @State private var apps = AppsModel()
    @State private var optimize = OptimizeModel()
    @State private var analyze = AnalyzeModel()
    @State private var doctor = DoctorModel()
    @State private var speed = SpeedTestModel()

    var body: some View {
        NavigationSplitView {
            List(selection: Binding<AppSection?>(get: { router.section }, set: { if let s = $0 { router.section = s } })) {
                ForEach(AppSection.allCases) { section in
                    SidebarRow(section: section, isSelected: router.section == section, badge: badge(for: section))
                        .tag(section)
                }
            }
            .listStyle(.sidebar)
            .safeAreaInset(edge: .top) { BrandHeader() }
            .safeAreaInset(edge: .bottom) { SidebarFooter() }
            .navigationSplitViewColumnWidth(min: 220, ideal: 236, max: 280)
        } detail: {
            detail
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(Citrus.canvas)
                .navigationTitle(router.section.title)
        }
    }

    @ViewBuilder private var detail: some View {
        switch router.section {
        case .clean: CleanView(model: clean)
        case .apps: AppsView(model: apps)
        case .optimize: OptimizeView(model: optimize)
        case .analyze: AnalyzeView(model: analyze)
        case .status: StatusView()
        case .speed: SpeedTestView(model: speed)
        case .doctor: DoctorView(model: doctor)
        }
    }

    private func badge(for section: AppSection) -> String? {
        switch section {
        case .clean: clean.phase == .review ? Fmt.bytes(clean.totalFound) : nil
        case .status: Fmt.percent(monitor.cpu)
        case .speed: speed.isRunning ? "…" : speed.last.map { Fmt.bitrate($0.download) }
        case .doctor: doctor.issues.isEmpty ? nil : "\(doctor.issues.count)"
        default: nil
        }
    }
}

private struct SidebarRow: View {
    let section: AppSection
    let isSelected: Bool
    let badge: String?

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: section.symbol)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(section.tint.deep)
                .frame(width: 24, height: 24)
                .background(RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .fill(section.tint.opacity(isSelected ? 0.6 : 0.25)))
            Text(section.title).font(.rounded(13.5, .medium))
            Spacer()
            if let badge {
                Text(badge).font(.rounded(10.5, .semibold)).monospacedDigit().foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 3)
    }
}

private struct BrandHeader: View {
    var body: some View {
        HStack(spacing: 10) {
            SliceGauge(progress: 1, segments: 8).frame(width: 30, height: 30)
            VStack(alignment: .leading, spacing: 0) {
                Text("Lemon").font(.rounded(18, .bold)).foregroundStyle(Citrus.ink)
                Text("Pressé, propre, rapide").font(.rounded(10.5)).foregroundStyle(Citrus.inkSoft)
            }
            Spacer()
        }
        .padding(.horizontal, 16)
        .padding(.top, 6)
        .padding(.bottom, 10)
    }
}

private struct SidebarFooter: View {
    @Environment(SystemMonitor.self) private var monitor
    @Environment(LemonSettings.self) private var settings

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                MiniSlice(value: monitor.disk.usedFraction, tint: loadTint(monitor.disk.usedFraction), size: 30)
                VStack(alignment: .leading, spacing: 1) {
                    Text("\(Fmt.bytes(monitor.disk.available)) libres").font(.rounded(12, .semibold)).foregroundStyle(Citrus.ink)
                    Text("sur \(Fmt.bytes(monitor.disk.total))").font(.rounded(10.5)).foregroundStyle(Citrus.inkSoft)
                }
            }
            if settings.totalCleaned > 0 {
                Label("\(Fmt.bytes(settings.totalCleaned)) pressés", systemImage: "drop.fill")
                    .font(.rounded(11, .medium)).foregroundStyle(Citrus.leafDeep)
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Citrus.cardAlt.opacity(0.8)))
        .padding(10)
    }
}
