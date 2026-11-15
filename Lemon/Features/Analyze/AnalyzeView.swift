import SwiftUI
import AppKit

struct AnalyzeView: View {
    @Bindable var model: AnalyzeModel
    @Environment(SystemMonitor.self) private var monitor

    var body: some View {
        VStack(spacing: 14) {
            toolbar
            if let error = model.error {
                HStack {
                    Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(Citrus.orange)
                    Text(error).font(.rounded(12.5)).foregroundStyle(Citrus.ink)
                    Spacer()
                    Button { model.error = nil } label: { Image(systemName: "xmark") }.buttonStyle(.plain)
                }
                .padding(12)
                .background(RoundedRectangle(cornerRadius: 12).fill(Citrus.orange.opacity(0.12)))
            }
            HStack(alignment: .top, spacing: 14) {
                Card(padding: 10) {
                    TreemapView(model: model)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
                .frame(maxHeight: .infinity)
                EntryList(model: model)
                    .frame(width: 360)
            }
            footer
        }
        .padding(20)
        .background(Citrus.canvas)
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

    private var toolbar: some View {
        HStack(spacing: 10) {
            Button { model.up() } label: { Image(systemName: "chevron.left") }
                .buttonStyle(.zest(.secondary, compact: true))
                .disabled(model.trail.count <= 1 && model.current == "/")
                .help("Dossier parent")
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 4) {
                    ForEach(Array(model.trail.enumerated()), id: \.offset) { index, path in
                        if index > 0 { Image(systemName: "chevron.right").font(.system(size: 9, weight: .bold)).foregroundStyle(Citrus.inkFaint) }
                        Button { model.jump(to: index) } label: {
                            Text(label(for: path))
                                .font(.rounded(13, index == model.trail.count - 1 ? .bold : .medium))
                                .foregroundStyle(index == model.trail.count - 1 ? Citrus.ink : Citrus.inkSoft)
                                .padding(.horizontal, 8).padding(.vertical, 4)
                                .background(Capsule().fill(index == model.trail.count - 1 ? Citrus.lemon.opacity(0.35) : .clear))
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            Spacer()
            if model.isScanning {
                HStack(spacing: 6) {
                    ProgressView().controlSize(.small)
                    Text(model.unsizedCount > 0 ? "Mesure de \(model.unsizedCount) dossiers…" : "Analyse…")
                        .font(.rounded(12)).foregroundStyle(Citrus.inkSoft)
                }
            }
            Menu {
                Button("Dossier personnel") { model.choose(homePath) }
                Button("Disque entier") { model.choose("/") }
                Button("Applications") { model.choose("/Applications") }
                Divider()
                Button("Choisir un dossier…") { pickFolder() }
            } label: { Label("Explorer", systemImage: "folder") }
                .menuStyle(.borderlessButton)
                .fixedSize()
            Toggle(isOn: Binding(get: { model.showHidden }, set: { _ in model.toggleHidden() })) {
                Text("Fichiers cachés").font(.rounded(12))
            }
            .toggleStyle(.switch).controlSize(.mini)
            Button { model.load(force: true) } label: { Image(systemName: "arrow.clockwise") }
                .buttonStyle(.zest(.secondary, compact: true))
                .help("Actualiser ce dossier")
        }
    }

    private var footer: some View {
        HStack(spacing: 16) {
            HStack(spacing: 6) {
                MiniSlice(value: monitor.disk.usedFraction, tint: loadTint(monitor.disk.usedFraction), size: 22)
                Text("Disque \(Fmt.bytes(monitor.disk.used)) / \(Fmt.bytes(monitor.disk.total))")
                    .font(.rounded(12, .medium)).foregroundStyle(Citrus.inkSoft)
                    .lineLimit(1).fixedSize()
            }
            Text("Vue actuelle \(Fmt.bytes(model.currentTotal))").font(.rounded(12, .medium)).foregroundStyle(Citrus.inkSoft)
            if let date = model.lastScanned[model.current] {
                Text("Analysé \(Fmt.relative(date))").font(.rounded(12)).foregroundStyle(Citrus.inkFaint)
            }
            Spacer()
            ForEach(model.kindBreakdown.prefix(5), id: \.kind) { item in
                HStack(spacing: 4) {
                    Circle().fill(item.kind.color).frame(width: 8, height: 8)
                    Text("\(item.kind.label) \(Fmt.bytes(item.size))").font(.rounded(11)).foregroundStyle(Citrus.inkSoft)
                }
            }
        }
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

    var body: some View {
        GeometryReader { geo in
            let shown = Array(model.entries.filter { $0.size > 0 }.prefix(80))
            let rects = Treemap.layout(shown.map { Double($0.size) }, in: CGRect(origin: .zero, size: geo.size))
            ZStack(alignment: .topLeading) {
                if shown.isEmpty {
                    if model.isScanning {
                        VStack(spacing: 12) {
                            SliceGauge(progress: 0.35, tint: Citrus.lemon, spinning: true).frame(width: 90, height: 90)
                            Text("On découpe les quartiers…").font(.rounded(13)).foregroundStyle(Citrus.inkSoft)
                        }
                        .frame(width: geo.size.width, height: geo.size.height)
                    } else {
                        EmptyState(symbol: "tray", title: "Rien à afficher", message: "Ce dossier est vide.")
                            .frame(width: geo.size.width, height: geo.size.height)
                    }
                }
                ForEach(Array(shown.enumerated()), id: \.element.id) { index, entry in
                    let r = rects[index].insetBy(dx: 1.5, dy: 1.5)
                    if r.width > 2 && r.height > 2 {
                        Button { model.activate(entry) } label: {
                            TreemapCell(entry: entry, rect: r,
                                        isHovered: hovered == entry.id,
                                        isHighlighted: model.highlighted == entry.id)
                        }
                        .buttonStyle(.plain)
                        .frame(width: r.width, height: r.height)
                        .offset(x: r.minX, y: r.minY)
                        .onHover { hovered = $0 ? entry.id : (hovered == entry.id ? nil : hovered) }
                        .accessibilityLabel("\(entry.name), \(Fmt.bytes(entry.size))")
                            .contextMenu { EntryMenu(model: model, entry: entry) }
                            .help("\(entry.name) · \(Fmt.bytes(entry.size))")
                    }
                }
            }
            // Pas d'animation pendant la mesure : les tailles changent trop souvent.
            .animation(model.isScanning ? nil : .spring(response: 0.45, dampingFraction: 0.85), value: shown.map(\.size))
        }
    }
}

private struct TreemapCell: View {
    let entry: DiskEntry
    let rect: CGRect
    let isHovered: Bool
    let isHighlighted: Bool

    var body: some View {
        ZStack(alignment: .topLeading) {
            RoundedRectangle(cornerRadius: min(10, min(rect.width, rect.height) / 4), style: .continuous)
                .fill(LinearGradient(colors: [entry.kind.color.opacity(isHovered ? 0.95 : 0.8), entry.kind.color.opacity(isHovered ? 0.75 : 0.55)],
                                     startPoint: .topLeading, endPoint: .bottomTrailing))
            RoundedRectangle(cornerRadius: min(10, min(rect.width, rect.height) / 4), style: .continuous)
                .strokeBorder(isHighlighted ? Citrus.ink : Color.white.opacity(0.25), lineWidth: isHighlighted ? 2 : 1)
            if rect.width > 70 && rect.height > 34 {
                VStack(alignment: .leading, spacing: 1) {
                    HStack(spacing: 4) {
                        Image(systemName: entry.kind.symbol).font(.system(size: 10, weight: .semibold))
                        Text(entry.name).font(.rounded(12, .semibold)).lineLimit(1)
                    }
                    Text(entry.sized ? Fmt.bytes(entry.size) : "Mesure…").font(.rounded(11)).opacity(0.8)
                }
                .foregroundStyle(Color(hex: 0x2A2610))
                .padding(7)
            }
        }
        .frame(width: rect.width, height: rect.height)
        .contentShape(Rectangle())
        .scaleEffect(isHovered ? 0.985 : 1)
    }
}

// MARK: - Liste

private struct EntryList: View {
    @Bindable var model: AnalyzeModel

    var body: some View {
        Card(padding: 0) {
            VStack(alignment: .leading, spacing: 0) {
                HStack {
                    Text("Trié par taille").font(.rounded(13, .bold)).foregroundStyle(Citrus.ink)
                    Spacer()
                    Text(Fmt.plural(model.entries.count, "élément")).font(.rounded(11)).foregroundStyle(Citrus.inkFaint)
                }
                .padding(14)
                Divider().overlay(Citrus.line)
                ScrollViewReader { proxy in
                    ScrollView {
                        LazyVStack(spacing: 0) {
                            ForEach(model.entries) { entry in
                                EntryRow(model: model, entry: entry, total: model.currentTotal).id(entry.id)
                            }
                        }
                    }
                    .onChange(of: model.highlighted) { _, id in
                        if let id { withAnimation { proxy.scrollTo(id, anchor: .center) } }
                    }
                }
            }
        }
        .frame(maxHeight: .infinity)
    }
}

private struct EntryRow: View {
    @Bindable var model: AnalyzeModel
    let entry: DiskEntry
    let total: Int64
    @State private var hovering = false

    var body: some View {
        let share = total > 0 ? Double(entry.size) / Double(total) : 0
        HStack(spacing: 10) {
            Button { model.activate(entry) } label: {
                HStack(spacing: 10) {
                    Image(nsImage: NSWorkspace.shared.icon(forFile: entry.path)).resizable().frame(width: 20, height: 20)
                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Text(entry.name).font(.rounded(12.5, .medium)).foregroundStyle(Citrus.ink).lineLimit(1).truncationMode(.middle)
                            Spacer(minLength: 6)
                            if entry.sized {
                                Text(Fmt.bytes(entry.size)).font(.rounded(12, .semibold)).monospacedDigit().foregroundStyle(Citrus.inkSoft)
                            } else {
                                ProgressView().controlSize(.mini)
                            }
                        }
                        JuiceBar(value: share, tint: entry.kind.color, height: 4)
                    }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            RoundIconButton(symbol: "trash", help: "Mettre à la Corbeille", tint: Citrus.bloodOrange) { model.pendingTrash = entry }
                .opacity(hovering ? 1 : 0)
        }
        .padding(.horizontal, 12).padding(.vertical, 7)
        .background(model.highlighted == entry.id ? Citrus.lemon.opacity(0.25) : (hovering ? Citrus.cardAlt.opacity(0.7) : .clear))
        .onHover { hovering = $0 }
        .contextMenu { EntryMenu(model: model, entry: entry) }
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
