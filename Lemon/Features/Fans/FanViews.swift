import SwiftUI

/// Bloc « Ventilateurs » du Moniteur : mode, vitesses et explication.
struct FanPanel: View {
    @State private var fans = FanController.shared

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            SectionTitle(text: "Ventilateurs") {
                if fans.pending != nil { ProgressView().controlSize(.mini) }
            }
            .frame(minHeight: 32)

            FanModePicker()
                .padding(.top, 4)

            Text((fans.pending ?? fans.mode).detail)
                .font(.ui(12))
                .foregroundStyle(Agrume.inkMuted)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 8)
                .padding(.bottom, 4)

            ForEach(fans.fans) { fan in
                VStack(spacing: 6) {
                    KeyValueRow(label: fans.fans.count > 1 ? "Ventilateur \(fan.id + 1)" : "Ventilateur",
                                value: FanController.rpm(fan.actual), height: 28, fontSize: 14)
                    ThinGauge(value: fan.fraction, fill: fan.fraction > 0.85 ? Agrume.warnBar : Agrume.ink)
                }
                .padding(.vertical, 6)
                .overlay(alignment: .bottom) { Hairline() }
                .help("Plage : \(FanController.rpm(fan.minimum)) à \(FanController.rpm(fan.maximum))")
            }

            if let message = fans.message {
                Label(message, systemImage: "exclamationmark.triangle")
                    .font(.ui(12))
                    .foregroundStyle(Agrume.amberInk)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 10)
            } else if !fans.helperInstalled {
                Text("Le premier réglage manuel installe un petit assistant système : macOS demande votre mot de passe une seule fois.")
                    .font(.ui(11))
                    .foregroundStyle(Agrume.inkFaint)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 10)
            }
        }
    }
}

/// Sélecteur Auto · Doux · Frais · Max, pleine largeur.
struct FanModePicker: View {
    var compact = false
    @State private var fans = FanController.shared

    var body: some View {
        let current = fans.pending ?? fans.mode
        HStack(spacing: 2) {
            ForEach(FanMode.allCases) { mode in
                let active = mode == current
                Button { fans.select(mode) } label: {
                    Text(mode.title)
                        .font(.ui(compact ? 11 : 13, active ? .semibold : .regular))
                        .foregroundStyle(active ? Agrume.ink : Agrume.inkSoft)
                        .frame(maxWidth: .infinity)
                        .frame(height: compact ? 24 : 30)
                        .background(Capsule().fill(active ? Agrume.pulp : .clear))
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .help(mode.detail)
                .accessibilityAddTraits(active ? .isSelected : [])
            }
        }
        .padding(2)
        .background(Capsule().strokeBorder(Agrume.chipLine))
        .disabled(fans.pending != nil)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Mode des ventilateurs")
    }
}

/// Ligne compacte du panneau de la barre des menus : température, vitesses et mode.
struct FanMenuRow: View {
    let thermal: ThermalSnapshot
    @State private var fans = FanController.shared

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Image(systemName: "thermometer.medium").font(.system(size: 11, weight: .semibold)).foregroundStyle(Agrume.inkSoft)
                if let t = thermal.cpu {
                    Text(Fmt.temperature(t)).font(.ui(12, .semibold)).monospacedDigit().foregroundStyle(ThermalLevel.tint(t))
                        .help(thermal.cpuPeak.map { "Processeur · cœur le plus chaud : \(Fmt.temperature($0))" } ?? "Processeur")
                }
                Spacer()
                if fans.isSupported {
                    Image(systemName: "fan").font(.system(size: 11, weight: .semibold)).foregroundStyle(Agrume.inkSoft)
                    Text(fans.summary).font(.ui(12, .semibold)).monospacedDigit().foregroundStyle(Agrume.ink)
                        .lineLimit(1).minimumScaleFactor(0.8)
                }
            }
            if fans.isSupported {
                FanModePicker(compact: true)
            }
            if let message = fans.message {
                Text(message).font(.ui(11)).foregroundStyle(Agrume.amberInk).fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

// MARK: - Températures

enum ThermalLevel {
    /// Au-delà, le Mac travaille fort ; il commence à se brider vers 100 °C.
    static let warm = 80.0
    static let hot = 95.0

    static func tint(_ celsius: Double) -> Color {
        celsius >= hot ? Agrume.danger : (celsius >= warm ? Agrume.amber : Agrume.ink)
    }
}

/// Bloc « Températures » du Moniteur.
struct ThermalPanel: View {
    let thermal: ThermalSnapshot
    var batteryFallback: Double?

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            SectionTitle("Températures")
                .frame(minHeight: 32)
            if let cpu = thermal.cpu {
                KeyValueRow(label: "Processeur", value: Fmt.temperature(cpu), valueColor: ThermalLevel.tint(cpu),
                            height: 36, fontSize: 14, divider: true)
                    .help("Moyenne des cœurs")
            }
            if let peak = thermal.cpuPeak, thermal.cpu != nil {
                KeyValueRow(label: "Cœur le plus chaud", value: Fmt.temperature(peak), valueColor: ThermalLevel.tint(peak),
                            height: 36, fontSize: 14, divider: true)
            }
            if let gpu = thermal.gpu {
                KeyValueRow(label: "Graphismes", value: Fmt.temperature(gpu), valueColor: ThermalLevel.tint(gpu),
                            height: 36, fontSize: 14, divider: true)
            }
            if let battery = thermal.battery ?? batteryFallback {
                KeyValueRow(label: "Batterie", value: Fmt.temperature(battery), valueColor: battery >= 40 ? Agrume.amber : Agrume.ink,
                            height: 36, fontSize: 14, divider: true)
            }
        }
    }
}
