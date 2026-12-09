import Foundation

/// Partagé entre Lemon et son assistant root : modes, constantes et interface XPC.
enum FanMode: Int, CaseIterable, Identifiable, Sendable {
    /// macOS décide (comportement d'origine).
    case auto = 0
    /// Souffle léger, à peine audible.
    case soft = 1
    /// Refroidissement soutenu.
    case cool = 2
    /// Pleine puissance.
    case max = 3

    var id: Int { rawValue }

    var title: String {
        switch self {
        case .auto: "Auto"
        case .soft: "Doux"
        case .cool: "Frais"
        case .max: "Max"
        }
    }

    var detail: String {
        switch self {
        case .auto: "macOS règle les ventilateurs selon la température."
        case .soft: "Souffle continu et discret, pour garder le Mac tiède."
        case .cool: "Refroidissement soutenu pour les longues tâches."
        case .max: "Pleine puissance : efficace, mais bruyant."
        }
    }

    /// Part de la plage [minimum, maximum] visée par le mode (nil : automatique).
    var rangeFraction: Double? {
        switch self {
        case .auto: nil
        case .soft: 0.3
        case .cool: 0.65
        case .max: 1
        }
    }
}

enum FanHelperInfo {
    static let label = "com.antoine.Lemon.FanHelper"
    /// À incrémenter à chaque changement de l'assistant : Lemon le réinstalle alors automatiquement.
    static let version = 1
    static let installedBinary = "/Library/PrivilegedHelperTools/\(label)"
    static let installedPlist = "/Library/LaunchDaemons/\(label).plist"
    /// Seule l'app Lemon peut piloter l'assistant.
    static let clientRequirement = "identifier \"com.antoine.Lemon\""
}

@objc protocol FanHelperProtocol {
    /// Applique un mode ; `error` vaut nil en cas de succès.
    func setMode(_ rawMode: Int, reply: @escaping (_ error: String?) -> Void)
    /// Mode réellement appliqué et version de l'assistant.
    func status(reply: @escaping (_ rawMode: Int, _ version: Int) -> Void)
}
