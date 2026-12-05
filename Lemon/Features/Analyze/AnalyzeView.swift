import SwiftUI
import AppKit

struct AnalyzeView: View {
    @Bindable var model: AnalyzeModel
    @Environment(SystemMonitor.self) private var monitor

    var body: some View {
        AgrumeScreen(scrolls: false) {
            header
            if let error = model.error {
                Callout {
                    HStack(spacing: 10) {
                        Text(error).font(.ui(13)).foregroundStyle(Agrume.amberInk)
                        Spacer()
                        Button("Fermer") { model.error = nil }.buttonStyle(.agrume(.link))
                    }
                }
                .padding(.top, 16)
            }
            TreemapView(model: model)
                .frame(maxWidth: .infinity, minHeight: 260, maxHeight: .infinity)
                .padding(.top, 28)
            footer.padding(.top, 18)
        }
        .onAppear { model.start() }
        .confirmationDialog("Mettre « \(model.pendingTrash?.name ?? "") » à la Corbeille ?",
                            isPresented: Binding(get: { model.pendingTrash != nil }, set: { if !$0 { model.pendingTrash = nil } }),
                            titleVisibility: .visible) {
            Button("Mettre à la Corbeille", role: .destructive) {
                if let e = model.pendingTrash { model.moveToTrash(e) }
                model.pendingTrash = nil
            }
        } message: {
            Text("\(model.pendingTrash.map { Fmt.bytes($0.size) } ?? "") · Vous pourrez le récupérer depuis la Corbeille.")
        }
    }

    // MARK: En-tête

    private var header: some View {
        HStack(alignment: .bottom, spacing: 24) {
            VStack(alignment: .leading, spacing: 0) {
                breadcrumb.frame(minHeight: 28, alignment: .leading)
                Text(model.isScanning && model.currentTotal == 0 ? "Mesure…" : "\(Fmt.bytes(model.currentTotal)).")
                    .displayStyle(.title)
                    .lineLimit(1).minimumScaleFactor(0.6)
                    .contentTransition(.numericText())
                    .padding(.top, 6)
                Text(subtitle).font(.ui(15)).foregroundStyle(Agrume.inkSoft).lineLimit(2)
                    .padding(.top, 10)
            }
            Spacer(minLength: 0)
            HStack(spacing: 16) {
                Toggle(isOn: Binding(get: { model.showHidden }, set: { _ in model.toggleHidden() })) {
                    Text("Fichiers cachés").font(.ui(13)).foregroundStyle(Agrume.inkSoft)
                }
                .toggleStyle(.checkbox)
                if model.trail.count > 1 || model.current != "/" {
                    Button("Dossier parent") { model.up() }
                        .buttonStyle(.agrume(.secondary, .small))
                        .disabled(model.trail.count <= 1 && model.current == "/")
                }
                Menu {
                    Button("Dossier personnel") { model.choose(homePath) }
                    Button("Disque entier") { model.choose("/") }
                    Button("Applications") { model.choose("/Applications") }
                    Divider()
                    Button("Autre dossier…") { pickFolder() }
                    Divider()
                    Button("Actualiser ce dossier") { model.load(force: true) }
                } label: {
                    Text("Choisir un dossier")
                }
                .menuStyle(.button)
                .buttonStyle(.agrume(.secondary, .small))
                .menuIndicator(.hidden)
                .fixedSize()
            }
            .fixedSize()
        }
    }

    private var breadcrumb: some View {
        HStack(spacing: 4) {
            Text("Espace disque ·").font(.ui(13, .medium)).foregroundStyle(Agrume.inkMuted)
            ForEach(Array(model.trail.enumerated()), id: \.offset) { index, path in
                if index > 0 { Text("›").font(.ui(13)).foregroundStyle(Agrume.inkFaint) }
                Button { model.jump(to: index) } label: {
                    Text(label(for: path))
                        .font(.ui(13, index == model.trail.count - 1 ? .semibold : .medium))
                        .foregroundStyle(index == model.trail.count - 1 ? Agrume.ink : Agrume.inkMuted)
                }
                .buttonStyle(.plain)
                .disabled(index == model.trail.count - 1)
            }
            if model.isScanning {
                ProgressView().controlSize(.mini).padding(.leading, 6)
                Text(model.unsizedCount > 0 ? "Mesure de \(model.unsizedCount) dossiers…" : "Analyse…")
                    .font(.ui(12)).foregroundStyle(Agrume.inkMuted)
            }
        }
        .lineLimit(1)
    }

    private var subtitle: String {
        let owner = model.current == homePath ? "votre dossier" : (model.current == "/" ? "ce disque" : "ce dossier")
        guard let top = model.entries.first, model.currentTotal > 0, !model.isScanning else {
            return "C'est le poids de \(owner)."
        }
        let share = Double(top.size) / Double(model.currentTotal)
        let words: String = switch share {
        case 0.9...: "presque tout"
        case 0.62...: "les deux tiers"
        case 0.45...: "la moitié"
        case 0.3...: "un tiers"
        case 0.22...: "un quart"
        default: "\(Int((share * 100).rounded())) %"
        }
        return "C'est le poids de \(owner). \(FileManager.default.displayName(atPath: top.path)) en prend \(words)."
    }

    // MARK: Pied

    private var footer: some View {
        let rest = Array(model.entries.filter { $0.size > 0 }.dropFirst(TreemapView.labelledCount(model)))
        return HStack(spacing: 24) {
            ForEach(rest.prefix(2)) { entry in
                (Text(FileManager.default.displayName(atPath: entry.path)).fontWeight(.semibold).foregroundColor(Agrume.ink)
                 + Text(" \(Fmt.bytes(entry.size))"))
                    .contextMenu { EntryMenu(model: model, entry: entry) }
                    .onTapGesture { model.activate(entry) }
            }
            if rest.count > 2 {
                (Text(Fmt.plural(rest.count - 2, "autre élément", "autres éléments")).fontWeight(.semibold).foregroundColor(Agrume.ink)
                 + Text(" moins de \(Fmt.bytes(rest[2].size + 1))"))
            }
            Spacer(minLength: 8)
            Text("Disque \(Fmt.bytes(monitor.disk.used)) / \(Fmt.bytes(monitor.disk.total))")
                .foregroundStyle(Agrume.inkMuted)
        }
        .font(.ui(13))
        .foregroundStyle(Agrume.inkSoft)
        .lineLimit(1)
    }

    private func label(for path: String) -> String {
        if path == homePath { return "Dossier personnel" }
        if path == "/" { return "Disque" }
        return FileManager.default.displayName(atPath: path)
    }

    private func pickFolder() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.prompt = "Analyser"
        if panel.runModal() == .OK, let url = panel.url { model.choose(url.path) }
    }
}

// MARK: - Treemap

private struct TreemapView: View {
    @Bindable var model: AnalyzeModel
    @State private var hovered: String?

    /// Nombre d'éléments dessinés comme tuiles nommées ; les suivants vont dans le pied.
    static func labelledCount(_ model: AnalyzeModel) -> Int { min(12, model.entries.filter { $0.size > 0 }.count) }

    var body: some View {
        GeometryReader { geo in
            let shown = Array(model.entries.filter { $0.size > 0 }.prefix(80))
            let rects = Treemap.layout(shown.map { Double($0.size) }, in: CGRect(origin: .zero, size: geo.size))
            ZStack(alignment: .topLeading) {
                if shown.isEmpty {
                    RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Agrume.pulpSoft)
                    Text(model.isScanning ? "On découpe les quartiers…" : "Ce dossier est vide.")
                        .font(.ui(14)).foregroundStyle(Agrume.inkSoft)
                        .frame(width: geo.size.width, height: geo.size.height)
                }
                ForEach(Array(shown.enumerated()), id: \.element.id) { index, entry in
                    let r = rects[index].insetBy(dx: 2, dy: 2)
                    if r.width > 2 && r.height > 2 {
                        Button { model.activate(entry) } label: {
                            TreemapCell(entry: entry, rect: r, color: color(for: index),
                                        isHovered: hovered == entry.id,
                                        isHighlighted: model.highlighted == entry.id,
                                        labelled: index < Self.labelledCount(model))
                        }
                        .buttonStyle(.plain)
                        .frame(width: r.width, height: r.height)
                        .offset(x: r.minX, y: r.minY)
                        .onHover { hovered = $0 ? entry.id : (hovered == entry.id ? nil : hovered) }
                        .accessibilityLabel("\(entry.name), \(Fmt.bytes(entry.size))")
                        .contextMenu { EntryMenu(model: model, entry: entry) }
                        .help("\(FileManager.default.displayName(atPath: entry.path)) · \(Fmt.bytes(entry.size))")
                    }
                }
            }
            .frame(width: geo.size.width, height: geo.size.height, alignment: .topLeading)
            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            // Pas d'animation pendant la mesure : les tailles changent trop souvent.
            .animation(model.isScanning ? nil : .spring(response: 0.45, dampingFraction: 0.85), value: shown.map(\.size))
        }
    }

    private func color(for index: Int) -> Color {
        let scale = Agrume.juiceScale
        return index < scale.count ? scale[index] : (index % 2 == 0 ? Agrume.restTrack : Agrume.rest)
    }
}

private struct TreemapCell: View {
    let entry: DiskEntry
    let rect: CGRect
    let color: Color
    let isHovered: Bool
    let isHighlighted: Bool
    let labelled: Bool

    var body: some View {
        let big = rect.width > 240 && rect.height > 140
        let medium = rect.width > 150 && rect.height > 90
        ZStack(alignment: .topLeading) {
            RoundedRectangle(cornerRadius: Agrume.Radius.bar, style: .continuous)
                .fill(color)
                .brightness(isHovered ? -0.04 : 0)
            if isHighlighted {
                RoundedRectangle(cornerRadius: Agrume.Radius.bar, style: .continuous)
                    .strokeBorder(Agrume.ink, lineWidth: 2)
            }
            if labelled && rect.width > 80 && rect.height > 44 {
                VStack(alignment: .leading, spacing: 0) {
                    Text(FileManager.default.displayName(atPath: entry.path))
                        .font(big ? .display(size: 24) : (medium ? .display(size: 20) : .ui(14, .semibold)))
                        .lineLimit(1)
                    Spacer(minLength: 2)
                    Text(entry.sized ? Fmt.bytes(entry.size) : "Mesure…")
                        .font(.ui(big ? 15 : (medium ? 14 : 12), big || medium ? .semibold : .regular))
                        .monospacedDigit()
                }
                // Le premier quartier reste jaune vif en sombre : texte encre fixe ; les autres suivent le thème.
                .foregroundStyle(color == Agrume.juiceScale[0] ? Color(hex: 0x1F1B10) : Agrume.ink)
                .padding(big ? 18 : (medium ? 16 : 12))
                .frame(width: rect.width, height: rect.height, alignment: .topLeading)
            }
        }
        .frame(width: rect.width, height: rect.height)
        .contentShape(Rectangle())
    }
}

private struct EntryMenu: View {
    let model: AnalyzeModel
    let entry: DiskEntry

    var body: some View {
        if entry.isDirectory { Button("Ouvrir dans Lemon") { model.open(entry) } }
        Button("Révéler dans le Finder") { FileRemover.reveal(entry.path) }
        Button("Ouvrir") { NSWorkspace.shared.open(URL(fileURLWithPath: entry.path)) }
        Button("Copier le chemin") { FileRemover.copyPath(entry.path) }
        Divider()
        Button("Mettre à la Corbeille…") { model.pendingTrash = entry }
    }
}
