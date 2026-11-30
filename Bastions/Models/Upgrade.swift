import Foundation

enum UpgradeKind: String, Codable, CaseIterable, Identifiable {
    case reinforcedWall, powerCannon, fastRepair, shield, scatterShot, extraPieces

    static let maxPermanent = 3
    static let maxTotal = 6

    var id: String { rawValue }

    var title: String {
        switch self {
        case .reinforcedWall: return L("Mur renforcé")
        case .powerCannon: return L("Canon puissant")
        case .fastRepair: return L("Réparation accélérée")
        case .shield: return L("Bouclier du cristal")
        case .scatterShot: return L("Tir à dispersion")
        case .extraPieces: return L("Réserve de pièces")
        }
    }

    var summary: String {
        switch self {
        case .reinforcedWall: return L("Chaque mur encaisse un coup de plus par niveau.")
        case .powerCannon: return L("Tes obus font plus de dégâts et portent plus loin.")
        case .fastRepair: return L("Deux coups de marteau et quatre secondes de plus à chaque réparation.")
        case .shield: return L("Un bouclier protège le cristal pendant les 8 premières secondes de chaque siège, par niveau.")
        case .scatterShot: return L("Chaque tir libère deux éclats supplémentaires autour de l’impact.")
        case .extraPieces: return L("Deux pièces de mur en plus à chaque phase de construction.")
        }
    }

    var icon: String {
        switch self {
        case .reinforcedWall: return "square.grid.3x3.fill"
        case .powerCannon: return "flame.fill"
        case .fastRepair: return "hammer.fill"
        case .shield: return "shield.lefthalf.filled"
        case .scatterShot: return "sparkles"
        case .extraPieces: return "shippingbox.fill"
        }
    }

    static func cost(forLevel level: Int) -> Int {
        [60, 130, 220][min(max(level, 0), 2)]
    }
}

/// Niveaux effectifs pendant une partie : améliorations permanentes + bonus choisis entre les vagues.
struct UpgradeLevels {
    private var levels: [UpgradeKind: Int] = [:]

    init(permanent: [String: Int], run: [UpgradeKind: Int]) {
        for kind in UpgradeKind.allCases {
            let total = (permanent[kind.rawValue] ?? 0) + (run[kind] ?? 0)
            levels[kind] = min(total, UpgradeKind.maxTotal)
        }
    }

    /// Citadelle commune : l'invité reprend tels quels les niveaux effectifs de l'hôte.
    init(levels: [UpgradeKind: Int]) {
        self.levels = levels
    }

    var all: [UpgradeKind: Int] { levels }

    subscript(kind: UpgradeKind) -> Int { levels[kind] ?? 0 }

    var wallMaxHP: Int { 3 + self[.reinforcedWall] }
    var shellDamage: Int { 2 + self[.powerCannon] }
    var blastRadius: Double { 0.55 + 0.07 * Double(self[.powerCannon]) }
    var cannonRange: Double { 12 + Double(self[.powerCannon]) }
    var repairCharges: Int { 3 + 2 * self[.fastRepair] }
    var bonusTime: Double { 4 * Double(self[.fastRepair]) }
    var shieldDuration: Double { 8 * Double(self[.shield]) }
    var fragments: Int { min(2 * self[.scatterShot], 6) }
    var bonusPieces: Int { 2 * self[.extraPieces] }
}
