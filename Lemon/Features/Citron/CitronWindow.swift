import SwiftUI
import AppKit

// MARK: - Fenêtre

/// Fenêtre ronde sans bordure : seule la tranche est visible, le reste est transparent.
private final class CitronNSWindow: NSWindow {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }
}

/// Apparence « Citron » : une fenêtre ronde qui remplace la fenêtre rectangulaire.
/// La couronne de quartiers sert de navigation, le cœur affiche l'écran choisi.
@MainActor
final class CitronWindowController {
    static let shared = CitronWindowController()
    static let diameter: CGFloat = 600

    private var window: NSWindow?

    var isVisible: Bool { window?.isVisible ?? false }

    func show() {
        if window == nil { window = makeWindow() }
        window?.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    func close() {
        window?.orderOut(nil)
    }

    private func makeWindow() -> NSWindow {
        let d = Self.diameter
        let window = CitronNSWindow(contentRect: NSRect(x: 0, y: 0, width: d, height: d),
                                    styleMask: [.borderless, .fullSizeContentView],
                                    backing: .buffered, defer: false)
        window.isOpaque = false
        window.backgroundColor = .clear
        window.hasShadow = true
        window.isMovableByWindowBackground = true
        window.isReleasedWhenClosed = false
        window.collectionBehavior = [.fullScreenNone]
        window.title = "Lemon"
        window.contentView = NSHostingView(rootView: CitronView()
            .environment(SystemMonitor.shared)
            .environment(LemonSettings.shared)
            .environment(Router.shared))
        window.center()
        window.setFrameAutosaveName("LemonCitron")
        // L'enregistrement ne doit restaurer que la position, pas une ancienne taille.
        window.setContentSize(NSSize(width: d, height: d))
        // L'ombre suit la forme ronde une fois le contenu dessiné.
        DispatchQueue.main.async { window.invalidateShadow() }
        return window
    }

    /// Ferme les fenêtres rectangulaires de la scène `main`.
    static func closeClassicWindows() {
        for w in NSApp.windows where w.identifier?.rawValue.hasPrefix("main") == true {
            w.close()
        }
    }
}

// MARK: - Vue

struct CitronView: View {
    @Environment(SystemMonitor.self) private var monitor
    @Environment(LemonSettings.self) private var settings
    @Environment(Router.self) private var router
    @Environment(\.openSettings) private var openSettings
    @State private var hovered: AppSection?

    private let sections = AppSection.allCases
    static let d = CitronWindowController.diameter
    static let rindWidth: CGFloat = 16
    static let pithWidth: CGFloat = 8
    static let rOut = d / 2 - rindWidth - pithWidth
    static let rIn: CGFloat = 200
    /// Rayon du cœur, où s'affiche l'écran.
    static let heart: CGFloat = rIn - 6

    var body: some View {
        let d = Self.d, r = d / 2, rIn = Self.rIn, rOut = Self.rOut

        ZStack {
            // Écorce et ziste : zone de déplacement de la fenêtre.
            // Mêmes aplats que la tranche de l'accueil (`SliceDecor`) : pas de dégradé ni de reflet.
            Circle().fill(Agrume.sliceRind)
            Circle().fill(Agrume.slicePith).padding(Self.rindWidth)
            // Écorce et ziste : on attrape la tranche par là pour la déplacer.
            WindowDragArea().clipShape(Circle())

            ForEach(Array(sections.enumerated()), id: \.element) { index, section in
                wedge(section, index: index)
            }

            // Une seule zone interactive pour toute la couronne : le quartier visé se déduit
            // de l'angle du pointeur (des boutons empilés pleine taille se masqueraient entre eux).
            Circle()
                .fill(Color.clear)
                .frame(width: rOut * 2, height: rOut * 2)
                .contentShape(Circle())
                .onContinuousHover(coordinateSpace: .local) { phase in
                    switch phase {
                    case .active(let p): hovered = section(at: p)
                    case .ended: hovered = nil
                    }
                }
                .onTapGesture(coordinateSpace: .local) { p in
                    if let section = section(at: p) { select(section) }
                }
                .accessibilityHidden(true)

            heart
                .frame(width: Self.heart * 2, height: Self.heart * 2)

            closeButton
                .offset(x: r * 0.68, y: -r * 0.68)
        }
        .frame(width: d, height: d)
        .clipShape(Circle())
        .contentShape(Circle())
        .contextMenu {
            Button("Fenêtre classique") { switchToClassic() }
            Button("Réglages…") { openSettings() }
            Divider()
            Button("Fermer") { CitronWindowController.shared.close() }
        }
        .tint(Agrume.ink)
    }

    // MARK: Cœur

    private var heart: some View {
        ZStack {
            Circle().fill(Agrume.paper)
            // Les zones vides du cœur déplacent aussi la fenêtre ; boutons et listes gardent leurs clics.
            WindowDragArea()
            CitronScreen(section: router.section)
                .id(router.section)
                .transition(.opacity)
            Circle().strokeBorder(Agrume.line, lineWidth: 1).allowsHitTesting(false)
        }
        .clipShape(Circle())
        .animation(.easeOut(duration: 0.18), value: router.section)
    }

    // MARK: Quartiers


    private func wedge(_ section: AppSection, index: Int) -> some View {
        let rIn = Self.rIn, rOut = Self.rOut
        let per = 360.0 / Double(sections.count)
        let start = Double(index) * per - 90
        let end = start + per
        let mid = Angle.degrees((start + end) / 2)
        let rLabel = (rIn + rOut) / 2
        let shape = Wedge(start: .degrees(start), end: .degrees(end), inner: rIn, outer: rOut)
        let isSelected = router.section == section
        let isHovered = hovered == section && !isSelected
        // Quartier actif : pulpe, comme la catégorie active ; survol : pulpe légère.
        let fill: Color = isSelected ? Agrume.pulp : isHovered ? Agrume.pulpSoft : Agrume.paper

        return ZStack {
            shape.fill(fill)
            shape.stroke(Agrume.slicePith, style: StrokeStyle(lineWidth: 6, lineJoin: .round))
            VStack(spacing: 4) {
                Image(systemName: section.symbol)
                    .font(.system(size: 15, weight: .medium))
                HStack(spacing: 5) {
                    if isSelected { Circle().fill(Agrume.juice).frame(width: 6, height: 6) }
                    Text(section.title)
                        .font(.ui(11.5, isSelected ? .semibold : .regular))
                        .lineLimit(1)
                        .fixedSize()
                }
            }
            .foregroundStyle(isSelected || isHovered ? Agrume.ink : Agrume.inkSoft)
            .offset(x: rLabel * cos(mid.radians), y: rLabel * sin(mid.radians))
        }
        .frame(width: Self.d, height: Self.d)
        .allowsHitTesting(false)
        .animation(.easeOut(duration: 0.15), value: isHovered)
        .animation(.easeOut(duration: 0.15), value: isSelected)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(section.title)
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
        .accessibilityAction { select(section) }
    }

    /// Quartier sous le point `p` (repère de la couronne), `nil` hors couronne.
    private func section(at p: CGPoint) -> AppSection? {
        let radius = Self.rOut
        let dx = p.x - radius, dy = p.y - radius
        let dist = (dx * dx + dy * dy).squareRoot()
        guard dist >= Self.rIn, dist <= radius else { return nil }
        let per = 360.0 / Double(sections.count)
        var angle = atan2(Double(dy), Double(dx)) * 180 / .pi + 90
        if angle < 0 { angle += 360 }
        return sections[min(Int(angle / per), sections.count - 1)]
    }

    private var closeButton: some View {
        Button { CitronWindowController.shared.close() } label: {
            Image(systemName: "xmark")
                .font(.system(size: 9, weight: .bold))
                .foregroundStyle(Agrume.inkSoft)
                .frame(width: 20, height: 20)
                .background(Circle().fill(Agrume.paper))
                .overlay(Circle().strokeBorder(Agrume.lineStrong, lineWidth: 1))
        }
        .buttonStyle(.plain)
        .help("Fermer")
        .accessibilityLabel("Fermer")
    }

    // MARK: Actions

    private func select(_ section: AppSection) {
        router.section = section
    }

    private func switchToClassic() {
        settings.windowStyle = .classic
        CitronWindowController.shared.close()
        router.showMain(router.section)
    }
}

/// Quartier : couronne entre deux rayons, centrée dans le cadre.
struct Wedge: Shape {
    var start: Angle
    var end: Angle
    var inner: CGFloat
    var outer: CGFloat

    func path(in rect: CGRect) -> Path {
        let c = CGPoint(x: rect.midX, y: rect.midY)
        var p = Path()
        p.addArc(center: c, radius: outer, startAngle: start, endAngle: end, clockwise: false)
        p.addArc(center: c, radius: inner, startAngle: end, endAngle: start, clockwise: true)
        p.closeSubpath()
        return p
    }
}

/// Zone qui déplace la fenêtre au glisser. Une fenêtre sans bordure ne se déplace pas
/// d'elle-même sous du contenu SwiftUI, même avec `isMovableByWindowBackground`.
struct WindowDragArea: NSViewRepresentable {
    func makeNSView(context: Context) -> NSView { DragView() }
    func updateNSView(_ nsView: NSView, context: Context) {}

    private final class DragView: NSView {
        override var mouseDownCanMoveWindow: Bool { true }
        override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
        override func mouseDown(with event: NSEvent) {
            window?.performDrag(with: event)
        }
    }
}
