import SwiftUI
import AppKit
import CoreText

// MARK: - Direction « Agrume »
//
// Source : canevas « Lemon — Directions DA de l'accueil », maquettes « C · … ».
// Les valeurs claires sont celles des maquettes ; les valeurs sombres sont une
// proposition (non maquettée) qui garde les mêmes rôles : papier, encre, jus.

enum Agrume {
    // Surfaces
    /// Fond de fenêtre (papier crème).
    static let paper = Color.adaptive(0xFFFCF2, 0x17140C)
    /// Fond tonal léger : encarts, cartes du moniteur.
    static let pulpSoft = Color.adaptive(0xFFF6D6, 0x231E12)
    /// Fond de sélection (catégorie active, quartier clair).
    static let pulp = Color.adaptive(0xFFF0B3, 0x3A3115)
    /// Rail des jauges sur fond `pulpSoft`.
    static let pulpTrack = Color.adaptive(0xEFE3BC, 0x3A3320)

    // Traits
    /// Filets, séparateurs de liste, bord de la barre latérale.
    static let line = Color.adaptive(0xEFE8D4, 0x2E2919)
    /// Bord des boutons secondaires.
    static let lineStrong = Color.adaptive(0xD9CFB2, 0x4A4330)
    /// Bord des puces (boutons « Relancer Dock », etc.).
    static let chipLine = Color.adaptive(0xEBDDAE, 0x4A4126)

    // Texte
    static let ink = Color.adaptive(0x1F1B10, 0xF6EFD9)
    /// Texte secondaire (sous-titres, libellés de navigation inactifs).
    static let inkSoft = Color.adaptive(0x5C5442, 0xCBC1A4)
    /// Texte tertiaire (sur-titres, chemins, méta).
    static let inkMuted = Color.adaptive(0x6F6750, 0xA89E80)
    /// Icônes discrètes (cadenas).
    static let inkFaint = Color.adaptive(0x8A8068, 0x857B62)

    // Jus (accent)
    /// Jaune de marque : point actif, segment principal, point du logo.
    static let juice = Color.adaptive(0xE8B400, 0xF2C230)
    /// Jaune vif : libellé du bouton principal sur encre.
    static let juiceBright = Color(hex: 0xFFD23F)
    /// Nuancier des segments de proportion, du plus fort au plus faible.
    static let juiceScale: [Color] = [
        Color.adaptive(0xE8B400, 0xE8B400),
        Color.adaptive(0xF3CF5A, 0xB8962F),
        Color.adaptive(0xF8E3A0, 0x7E6A2E),
        Color.adaptive(0xFBEFC6, 0x5A4D28),
    ]
    /// Segment « reste » / « autres ».
    static let rest = Color.adaptive(0xE3DCC8, 0x3A3528)
    /// Rail de proportion (part non sélectionnée).
    static let restTrack = Color.adaptive(0xF1E9D2, 0x2E2919)

    // Bouton principal : encre sur clair, jus sur sombre.
    static let primaryFill = Color.adaptive(0x1F1B10, 0xFFD23F)
    static let primaryLabel = Color.adaptive(0xFFD23F, 0x1F1B10)

    // Statuts
    /// Succès : « déjà pressés », « tout est actif ».
    static let leaf = Color.adaptive(0x2F6B2A, 0x8FCB7E)
    /// Compteur d'alerte (badge Bilan).
    static let amber = Color.adaptive(0xA35A00, 0xF0A54A)
    /// Numéros de la liste Bilan.
    static let amberNumeral = Color.adaptive(0xC27A00, 0xF0B44A)
    /// Valeur à surveiller (batterie dans le Bilan).
    static let amberValue = Color.adaptive(0x8A4E00, 0xF0B060)
    /// Pastille d'avertissement (« À vérifier », « Accès disque limité »).
    static let amberSoft = Color.adaptive(0xFFF0D6, 0x3A2A12)
    static let amberInk = Color.adaptive(0x7A4300, 0xFFC98A)
    /// Carte en alerte (batterie faible).
    static let warnCard = Color.adaptive(0xFFE9C7, 0x3A2810)
    static let warnInk = Color.adaptive(0x6B3B00, 0xFFC98A)
    static let warnTrack = Color.adaptive(0xF3D3A0, 0x5A3E18)
    static let warnBar = Color.adaptive(0xB35F00, 0xF0A54A)
    /// Action destructive (désinstaller, supprimer).
    static let danger = Color.adaptive(0xB3261E, 0xFF8A80)
    static let dangerSoft = Color.adaptive(0xFCE3DF, 0x3D1B17)

    // Décor
    static let sliceRind = Color.adaptive(0xFFE27A, 0x3A3115)
    static let slicePith = Color.adaptive(0xFFF0B3, 0x27210F)

    enum Space {
        static let xxs: CGFloat = 4
        static let xs: CGFloat = 8
        static let sm: CGFloat = 12
        static let md: CGFloat = 16
        static let lg: CGFloat = 24
        static let xl: CGFloat = 32
        static let xxl: CGFloat = 40
        /// Marges de l'écran d'accueil.
        static let heroInsets = EdgeInsets(top: 52, leading: 56, bottom: 40, trailing: 56)
        /// Marges des autres écrans.
        static let screenInsets = EdgeInsets(top: 44, leading: 48, bottom: 32, trailing: 48)
    }

    enum Radius {
        static let bar: CGFloat = 4
        static let field: CGFloat = 12
        static let callout: CGFloat = 14
        static let card: CGFloat = 16
    }

    static let sidebarWidth: CGFloat = 200
}

// MARK: - Typographie

/// Bricolage Grotesque, embarquée dans `Resources/Fonts` et enregistrée au lancement.
enum DisplayFont {
    private static let wght: Int = 0x77676874
    private static let opsz: Int = 0x6F70737A
    private static let wdth: Int = 0x77647468

    private static let base: CTFont? = {
        guard let url = Bundle.main.url(forResource: "BricolageGrotesque", withExtension: "ttf"),
              let descs = CTFontManagerCreateFontDescriptorsFromURL(url as CFURL) as? [CTFontDescriptor],
              let first = descs.first else { return nil }
        CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil)
        return CTFontCreateWithFontDescriptor(first, 16, nil)
    }()

    nonisolated(unsafe) private static var cache: [String: NSFont] = [:]

    /// Police d'affichage à la taille et la graisse données (200…800), optique réglée sur la taille.
    static func nsFont(size: CGFloat, weight: CGFloat) -> NSFont {
        let key = "\(size)-\(weight)"
        if let f = cache[key] { return f }
        guard let base else { return .systemFont(ofSize: size, weight: .heavy) }
        let variation: [Int: CGFloat] = [wght: weight, opsz: min(max(size, 12), 96), wdth: 100]
        let desc = CTFontDescriptorCreateWithAttributes([kCTFontVariationAttribute: variation] as CFDictionary)
        let font = CTFontCreateCopyWithAttributes(base, size, nil, desc) as NSFont
        cache[key] = font
        return font
    }

    static func register() { _ = base }
}

/// Styles de titre de la direction Agrume (Bricolage Grotesque).
enum DisplayStyle {
    /// Accueil : 96 / 800 / −4 / interligne 0,95.
    case hero
    /// Titre d'écran : 64 / 800 / −2,5.
    case title
    /// Chiffre de carte : 40 / 800 / −1.
    case stat
    /// Titre de bloc : 24 / 700.
    case block
    /// Titre de section : 22 / 700 / −0,4.
    case section
    /// Logo « lemon. » : 22 / 800 / −0,5.
    case wordmark
    /// Numéro de liste : 22 / 800.
    case numeral
    /// Sous-section : 18 / 700.
    case subsection

    var size: CGFloat {
        switch self {
        case .hero: 96
        case .title: 64
        case .stat: 40
        case .block: 24
        case .section, .wordmark, .numeral: 22
        case .subsection: 18
        }
    }

    var weight: CGFloat {
        switch self {
        case .hero, .title, .stat, .wordmark, .numeral: 800
        case .block, .section, .subsection: 700
        }
    }

    var tracking: CGFloat {
        switch self {
        case .hero: -4
        case .title: -2.5
        case .stat: -1
        case .section: -0.4
        case .wordmark: -0.5
        default: 0
        }
    }
}

extension Font {
    /// Titres : Bricolage Grotesque.
    static func display(_ style: DisplayStyle) -> Font {
        Font(DisplayFont.nsFont(size: style.size, weight: style.weight) as CTFont)
    }

    static func display(size: CGFloat, weight: CGFloat = 700) -> Font {
        Font(DisplayFont.nsFont(size: size, weight: weight) as CTFont)
    }

    /// Texte courant : police système.
    static func ui(_ size: CGFloat, _ weight: Font.Weight = .regular) -> Font {
        .system(size: size, weight: weight)
    }
}

extension View {
    /// Applique un style de titre Agrume (police, approche, interlignage serré).
    func displayStyle(_ style: DisplayStyle) -> some View {
        modifier(DisplayStyleModifier(style: style))
    }
}

private struct DisplayStyleModifier: ViewModifier {
    let style: DisplayStyle

    func body(content: Content) -> some View {
        content
            .font(.display(style))
            .tracking(style.tracking)
            .foregroundStyle(Agrume.ink)
    }
}

// MARK: - Boutons

struct AgrumeButtonStyle: ButtonStyle {
    enum Kind { case primary, secondary, tonal, danger, chip, link }
    enum Size {
        /// 50 pt : accueil.
        case large
        /// 46 pt : en-têtes d'écran.
        case regular
        /// 40 pt : actions secondaires d'en-tête.
        case small
        /// 36 pt : action en ligne.
        case mini

        var height: CGFloat {
            switch self { case .large: 50; case .regular: 46; case .small: 40; case .mini: 36 }
        }
        var fontSize: CGFloat {
            switch self { case .large: 15; case .regular: 14; case .small, .mini: 13 }
        }
    }

    var kind: Kind = .primary
    var size: Size = .regular

    func makeBody(configuration: Configuration) -> some View {
        AgrumeButtonBody(configuration: configuration, kind: kind, size: size)
    }
}

private struct AgrumeButtonBody: View {
    let configuration: ButtonStyleConfiguration
    let kind: AgrumeButtonStyle.Kind
    let size: AgrumeButtonStyle.Size
    @Environment(\.isEnabled) private var isEnabled
    @State private var hovering = false

    var body: some View {
        configuration.label
            .font(.ui(kind == .chip ? 13 : size.fontSize, weight))
            .lineLimit(1)
            .padding(.horizontal, horizontalPadding)
            .frame(height: kind == .chip ? 32 : (kind == .link ? 32 : size.height))
            .foregroundStyle(foreground)
            .background(Capsule(style: .continuous).fill(background))
            .overlay(Capsule(style: .continuous).strokeBorder(border, lineWidth: kind == .secondary ? 1.5 : 1))
            .brightness(hovering && isEnabled && kind == .primary ? 0.06 : 0)
            .opacity(isEnabled ? (configuration.isPressed ? 0.75 : 1) : 0.4)
            .contentShape(Capsule())
            .onHover { hovering = $0 }
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }

    private var weight: Font.Weight {
        switch kind {
        case .primary, .tonal, .danger, .link: .semibold
        case .secondary: .medium
        case .chip: .regular
        }
    }

    private var horizontalPadding: CGFloat {
        switch kind {
        case .primary, .danger: size == .large ? 30 : (size == .mini ? 16 : 24)
        case .secondary: size == .large ? 24 : (size == .small ? 18 : 20)
        case .tonal: 16
        case .chip: 14
        case .link: 0
        }
    }

    private var foreground: Color {
        switch kind {
        case .primary: Agrume.primaryLabel
        case .secondary, .chip, .link: Agrume.ink
        case .tonal: Agrume.warnInk
        case .danger: .white
        }
    }

    private var background: Color {
        switch kind {
        case .primary: Agrume.primaryFill
        case .secondary, .link: hovering && isEnabled ? Agrume.pulpSoft : .clear
        case .tonal: Agrume.amberSoft
        case .danger: Agrume.danger
        case .chip: hovering && isEnabled ? Agrume.pulpSoft : Agrume.paper
        }
    }

    private var border: Color {
        switch kind {
        case .secondary: Agrume.lineStrong
        case .chip: Agrume.chipLine
        default: .clear
        }
    }
}

extension ButtonStyle where Self == AgrumeButtonStyle {
    static func agrume(_ kind: AgrumeButtonStyle.Kind = .primary, _ size: AgrumeButtonStyle.Size = .regular) -> AgrumeButtonStyle {
        AgrumeButtonStyle(kind: kind, size: size)
    }
}

// MARK: - En-tête d'écran

/// Sur-titre, grand titre Bricolage, phrase d'appui, actions alignées en bas à droite.
struct ScreenHeader<Actions: View>: View {
    let eyebrow: String
    let title: String
    var subtitle: String? = nil
    /// `true` : actions sous le titre (Bilan) ; `false` : à droite (par défaut).
    var actionsBelow = false
    /// Pastille d'avertissement à côté du sur-titre (ex. accès disque limité).
    var alert: String? = nil
    var alertAction: (() -> Void)? = nil
    @ViewBuilder var actions: Actions

    var body: some View {
        if actionsBelow {
            VStack(alignment: .leading, spacing: 20) {
                text
                HStack(spacing: 10) { actions }
            }
        } else {
            HStack(alignment: .bottom, spacing: 24) {
                text
                Spacer(minLength: 0)
                HStack(spacing: 10) { actions }.fixedSize()
            }
        }
    }

    private var text: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 10) {
                Text(eyebrow).font(.ui(13, .medium)).foregroundStyle(Agrume.inkMuted)
                    .contentTransition(.numericText())
                if let alert, let alertAction { AlertPill(text: alert, action: alertAction) }
            }
            .frame(minHeight: 28, alignment: .leading)
            Text(title)
                .displayStyle(.title)
                .lineLimit(1).minimumScaleFactor(0.6)
                .contentTransition(.numericText())
                .padding(.top, 6)
            if let subtitle {
                Text(subtitle).font(.ui(15)).foregroundStyle(Agrume.inkSoft)
                    .lineLimit(2)
                    .padding(.top, 10)
            }
        }
    }
}

extension ScreenHeader where Actions == EmptyView {
    init(eyebrow: String, title: String, subtitle: String? = nil) {
        self.init(eyebrow: eyebrow, title: title, subtitle: subtitle) { EmptyView() }
    }
}

/// Conteneur d'écran : fond papier, marges Agrume, défilement vertical.
struct AgrumeScreen<Content: View>: View {
    var insets = Agrume.Space.screenInsets
    var scrolls = true
    @ViewBuilder var content: Content

    var body: some View {
        Group {
            if scrolls {
                ScrollView {
                    VStack(alignment: .leading, spacing: 0) { content }
                        .padding(insets)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .scrollContentBackground(.hidden)
            } else {
                VStack(alignment: .leading, spacing: 0) { content }
                    .padding(insets)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            }
        }
        .background(Agrume.paper)
        .foregroundStyle(Agrume.ink)
    }
}

// MARK: - Titres de section

struct SectionTitle<Trailing: View>: View {
    let text: String
    var style: DisplayStyle = .subsection
    @ViewBuilder var trailing: Trailing

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(text).displayStyle(style)
            Spacer(minLength: 8)
            trailing
        }
        .padding(.bottom, 6)
        .accessibilityAddTraits(.isHeader)
    }
}

extension SectionTitle where Trailing == EmptyView {
    init(_ text: String, style: DisplayStyle = .subsection) {
        self.init(text: text, style: style) { EmptyView() }
    }
}

// MARK: - Proportions

struct ProportionSegment: Identifiable {
    let id: String
    let value: Double
    let color: Color
}

/// Barre segmentée (dossier personnel, part sélectionnée). Coins 4 pt aux extrémités, 3 pt d'écart.
struct ProportionBar: View {
    let segments: [ProportionSegment]
    var height: CGFloat = 14
    var gap: CGFloat = 3

    var body: some View {
        GeometryReader { geo in
            let visible = segments.filter { $0.value > 0 }
            let total = visible.reduce(0) { $0 + $1.value }
            let usable = max(0, geo.size.width - gap * CGFloat(max(visible.count - 1, 0)))
            HStack(spacing: gap) {
                ForEach(Array(visible.enumerated()), id: \.element.id) { index, s in
                    UnevenRoundedRectangle(
                        topLeadingRadius: index == 0 ? Agrume.Radius.bar : 0,
                        bottomLeadingRadius: index == 0 ? Agrume.Radius.bar : 0,
                        bottomTrailingRadius: index == visible.count - 1 ? Agrume.Radius.bar : 0,
                        topTrailingRadius: index == visible.count - 1 ? Agrume.Radius.bar : 0
                    )
                    .fill(s.color)
                    .frame(width: total > 0 ? max(2, usable * s.value / total) : 0)
                }
            }
        }
        .frame(height: height)
        .animation(.spring(response: 0.6, dampingFraction: 0.9), value: segments.map(\.value))
        .accessibilityHidden(true)
    }
}

/// Pastille + libellé + valeur, pour la légende d'une barre de proportion.
struct LegendItem: View {
    let color: Color
    let title: String
    let value: String

    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            RoundedRectangle(cornerRadius: 3).fill(color).frame(width: 10, height: 10).padding(.top, 4)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.ui(13, .semibold)).foregroundStyle(Agrume.ink).lineLimit(1)
                Text(value).font(.ui(12)).foregroundStyle(Agrume.inkMuted).monospacedDigit()
            }
        }
        .accessibilityElement(children: .combine)
    }
}

/// Jauge fine 4 pt (cartes du moniteur).
struct ThinGauge: View {
    var value: Double
    var fill: Color = Agrume.ink
    var track: Color = Agrume.pulpTrack

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                RoundedRectangle(cornerRadius: 2).fill(track)
                RoundedRectangle(cornerRadius: 2).fill(fill)
                    .frame(width: geo.size.width * min(max(value, 0), 1))
            }
        }
        .frame(height: 4)
        .animation(.spring(response: 0.6, dampingFraction: 0.9), value: value)
    }
}

// MARK: - Petits éléments

/// Étiquette d'état (« À vérifier »).
struct Tag: View {
    enum Tone { case amber, leaf, neutral, danger }
    let text: String
    var tone: Tone = .amber

    var body: some View {
        Text(text)
            .font(.ui(11, .semibold))
            .padding(.horizontal, 8)
            .padding(.vertical, 2)
            .foregroundStyle(foreground)
            .background(Capsule().fill(background))
            .fixedSize()
    }

    private var foreground: Color {
        switch tone {
        case .amber: Agrume.amberInk
        case .leaf: Agrume.leaf
        case .neutral: Agrume.inkSoft
        case .danger: Agrume.danger
        }
    }

    private var background: Color {
        switch tone {
        case .amber: Agrume.amberSoft
        case .leaf: Agrume.leaf.opacity(0.12)
        case .neutral: Agrume.pulpSoft
        case .danger: Agrume.dangerSoft
        }
    }
}

/// Pastille d'avertissement cliquable (« Accès disque limité · Activer »).
struct AlertPill: View {
    let text: String
    var symbol = "shield"
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                Image(systemName: symbol).font(.system(size: 11, weight: .bold))
                Text(text).font(.ui(12, .semibold))
            }
            .padding(.horizontal, 10)
            .frame(height: 28)
            .foregroundStyle(Agrume.amberInk)
            .background(Capsule().fill(Agrume.amberSoft))
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
    }
}

/// Encart tonal (barre « Un élément se fige ? »).
struct Callout<Content: View>: View {
    @ViewBuilder var content: Content

    var body: some View {
        content
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: Agrume.Radius.callout, style: .continuous).fill(Agrume.pulpSoft))
    }
}

/// Carte de mesure du moniteur : libellé, grand chiffre, jauge, note.
struct StatCard: View {
    let title: String
    let value: String
    var fraction: Double? = nil
    var note: String? = nil
    var warning = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(title).font(.ui(13)).foregroundStyle(warning ? Agrume.warnInk : Agrume.inkSoft)
            Text(value)
                .displayStyle(.stat)
                .foregroundStyle(warning ? Agrume.warnInk : Agrume.ink)
                .monospacedDigit()
                .contentTransition(.numericText())
                .lineLimit(1).minimumScaleFactor(0.6)
                .padding(.top, 6)
            if let fraction {
                ThinGauge(value: fraction,
                          fill: warning ? Agrume.warnBar : Agrume.ink,
                          track: warning ? Agrume.warnTrack : Agrume.pulpTrack)
                    .padding(.top, 12)
            }
            if let note {
                Text(note).font(.ui(12)).foregroundStyle(warning ? Agrume.warnInk : Agrume.inkSoft)
                    .lineLimit(1).minimumScaleFactor(0.85)
                    .padding(.top, 10)
            }
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: Agrume.Radius.card, style: .continuous)
            .fill(warning ? Agrume.warnCard : Agrume.pulpSoft))
        .accessibilityElement(children: .combine)
    }
}

/// Ligne « libellé … valeur » (Bilan, réseau).
struct KeyValueRow: View {
    let label: String
    let value: String
    var valueColor: Color = Agrume.ink
    var height: CGFloat = 30
    var fontSize: CGFloat = 13
    var divider = false

    var body: some View {
        HStack {
            Text(label).foregroundStyle(divider ? Agrume.inkSoft : Agrume.inkMuted)
            Spacer(minLength: 8)
            Text(value).fontWeight(.semibold).foregroundStyle(valueColor).monospacedDigit()
                .lineLimit(1).truncationMode(.middle)
        }
        .font(.ui(fontSize))
        .frame(height: height)
        .overlay(alignment: .bottom) { if divider { Agrume.line.frame(height: 1) } }
        .accessibilityElement(children: .combine)
    }
}

/// Filet de séparation de liste.
struct Hairline: View {
    var body: some View { Agrume.line.frame(height: 1) }
}

/// Case à cocher Agrume : encre pleine, coche blanche.
struct AgrumeCheckbox: View {
    var state: CheckState
    var disabled = false
    var size: CGFloat = 18
    var label: String = ""
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            ZStack {
                RoundedRectangle(cornerRadius: 4, style: .continuous)
                    .fill(state == .off ? Agrume.paper : Agrume.ink)
                RoundedRectangle(cornerRadius: 4, style: .continuous)
                    .strokeBorder(state == .off ? Agrume.lineStrong : Agrume.ink, lineWidth: 1.5)
                if state == .on {
                    Image(systemName: "checkmark").font(.system(size: size * 0.55, weight: .bold)).foregroundStyle(Agrume.paper)
                } else if state == .mixed {
                    Capsule().fill(Agrume.paper).frame(width: size * 0.45, height: 2)
                }
            }
            .frame(width: size, height: size)
            .opacity(disabled ? 0.35 : 1)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(disabled)
        .accessibilityLabel(label)
        .accessibilityValue(state == .on ? "coché" : state == .mixed ? "partiel" : "non coché")
    }
}

/// Tranche de citron décorative (accueil) : écorce, pulpe et 8 quartiers.
struct SliceDecor: View {
    var body: some View {
        GeometryReader { geo in
            let s = min(geo.size.width, geo.size.height)
            ZStack {
                Circle().fill(Agrume.sliceRind)
                Circle().fill(Agrume.slicePith).padding(s * (26.0 / 380))
                Path { p in
                    let c = CGPoint(x: s / 2, y: s / 2), r = s * (160.0 / 380)
                    for i in 0..<4 {
                        let a = Double(i) * .pi / 4
                        p.move(to: CGPoint(x: c.x + r * cos(a), y: c.y + r * sin(a)))
                        p.addLine(to: CGPoint(x: c.x - r * cos(a), y: c.y - r * sin(a)))
                    }
                }
                .stroke(Agrume.sliceRind, lineWidth: s * (10.0 / 380))
                Circle().fill(Agrume.sliceRind).frame(width: s * (32.0 / 380))
            }
        }
        .aspectRatio(1, contentMode: .fit)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// Logo texte « lemon. ».
struct Wordmark: View {
    var body: some View {
        (Text("lemon") + Text(".").foregroundColor(Agrume.juice))
            .displayStyle(.wordmark)
            .accessibilityLabel("Lemon")
    }
}

// MARK: - Onglets

/// Onglets de sous-section (Applications) : pastille pulpe sur l'onglet actif.
struct SegmentTabs<Value: Hashable>: View {
    @Binding var selection: Value
    let options: [(value: Value, title: String)]

    var body: some View {
        HStack(spacing: 4) {
            ForEach(options, id: \.value) { option in
                let active = option.value == selection
                Button { selection = option.value } label: {
                    Text(option.title)
                        .font(.ui(14, active ? .semibold : .regular))
                        .foregroundStyle(active ? Agrume.ink : Agrume.inkSoft)
                        .padding(.horizontal, 14)
                        .frame(height: 34)
                        .background(Capsule().fill(active ? Agrume.pulp : .clear))
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(active ? .isSelected : [])
            }
        }
    }
}

// MARK: - Mise en page

/// Disposition en ligne qui passe à la ligne suivante (puces de réparation express).
struct FlowLayout: Layout {
    var spacing: CGFloat = 8

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let rows = arrange(width: proposal.width ?? .infinity, subviews: subviews)
        let width = rows.map { $0.width }.max() ?? 0
        let height = rows.reduce(0) { $0 + $1.height } + spacing * CGFloat(max(rows.count - 1, 0))
        return CGSize(width: proposal.width ?? width, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var y = bounds.minY
        for row in arrange(width: bounds.width, subviews: subviews) {
            var x = bounds.minX
            for index in row.indices {
                let size = subviews[index].sizeThatFits(.unspecified)
                subviews[index].place(at: CGPoint(x: x, y: y + (row.height - size.height) / 2), proposal: ProposedViewSize(size))
                x += size.width + spacing
            }
            y += row.height + spacing
        }
    }

    private struct Row { var indices: [Int] = []; var width: CGFloat = 0; var height: CGFloat = 0 }

    private func arrange(width: CGFloat, subviews: Subviews) -> [Row] {
        var rows: [Row] = [Row()]
        for (i, sub) in subviews.enumerated() {
            let size = sub.sizeThatFits(.unspecified)
            let extra = rows[rows.count - 1].indices.isEmpty ? size.width : size.width + spacing
            if rows[rows.count - 1].width + extra > width && !rows[rows.count - 1].indices.isEmpty {
                rows.append(Row())
            }
            let added = rows[rows.count - 1].indices.isEmpty ? size.width : size.width + spacing
            rows[rows.count - 1].indices.append(i)
            rows[rows.count - 1].width += added
            rows[rows.count - 1].height = max(rows[rows.count - 1].height, size.height)
        }
        return rows
    }
}
