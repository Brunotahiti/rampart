import CoreGraphics
import Foundation

struct GameSettings: Codable, Equatable {
    var musicVolume = 0.5
    var sfxVolume = 0.8
    var vibrations = true
    var reduceEffects = false
    /// Optionnel pour rester lisible par les sauvegardes antérieures. Désactivé par défaut :
    /// le jeu ne demande aucun compte tant que le joueur ne l'a pas choisi.
    var gameCenter: Bool?
}

enum GameMode: Codable, Hashable {
    case campaign(Int)
    case survival
    case daily(String)
    /// Deux joueurs : la graine partagée garantit les mêmes vagues sur les deux appareils.
    case duel(UInt64)
    case alliance(UInt64)

    var isDuel: Bool {
        if case .duel = self { return true }
        return false
    }

    var isMultiplayer: Bool {
        switch self {
        case .duel, .alliance: return true
        default: return false
        }
    }

    var level: LevelDefinition {
        switch self {
        case .campaign(let index):
            return LevelCatalog.campaign[min(max(index, 0), LevelCatalog.campaign.count - 1)]
        case .survival:
            return LevelCatalog.survival
        case .daily(let key):
            return LevelCatalog.daily(key: key)
        case .duel(let seed):
            return LevelCatalog.multiplayer(seed: seed, endless: true)
        case .alliance(let seed):
            return LevelCatalog.multiplayer(seed: seed, endless: false)
        }
    }

    var title: String {
        switch self {
        case .campaign(let index): return L("Niveau %lld — %@", index + 1, level.name)
        case .survival: return L("Survie")
        case .daily: return L("Défi du jour")
        case .duel: return L("Duel — 1 contre 1")
        case .alliance: return L("Alliance — 2 contre l’ordinateur")
        }
    }
}

/// État complet d'une partie en cours : permet de reprendre à la seconde près.
struct LiveState: Codable {
    var timeRemaining: Double
    var clock: Double
    var siegeClock: Double
    var shieldTime: Double
    var cannons: [Cannon]
    var enemies: [Enemy]
    var projectiles: [Projectile]
    var pendingSpawns: [SpawnSpec]
    var windBase: CGVector
    var rng: SeededRNG
    var nextID: Int
    var currentPiece: Piece
    var nextPiece: Piece
    var piecesLeft: Int
    var repairCharges: Int
    var target: CGPoint?
    var selectedCannon: Int?
    var opening: [PieceShape]
    var upgradeChoices: [UpgradeKind]
}

/// Instantané d'une partie. `live` absent (anciennes sauvegardes) : reprise au début de la phase.
struct SavedGame: Codable {
    var mode: GameMode
    var phase: GamePhase
    var waveIndex: Int
    var walls: [Cell: Int]
    var crystalHP: Int
    var score: Int
    var runUpgrades: [UpgradeKind: Int]
    var enemiesDestroyed: Int
    var enemiesSpawned: Int
    var wavesCleared: Int
    var live: LiveState?
}

struct SaveData: Codable {
    var unlocked = 1
    var stars: [Int: Int] = [:]
    var bestScores: [Int: Int] = [:]
    var survivalBest = 0
    var dailyBest: [String: Int] = [:]
    var shards = 0
    var upgrades: [String: Int] = [:]
    var settings = GameSettings()
    var savedGame: SavedGame?
    var tutorialDone = false
}

/// Progression et réglages, enregistrés localement en JSON dans UserDefaults.
final class ProgressStore: ObservableObject {
    static let shared = ProgressStore()
    private static let key = "bastions.save.v1"

    @Published var data: SaveData {
        didSet { persist() }
    }

    private init() {
        if let raw = UserDefaults.standard.data(forKey: Self.key),
           let decoded = try? JSONDecoder().decode(SaveData.self, from: raw) {
            data = decoded
        } else {
            data = SaveData()
        }
    }

    private func persist() {
        if let raw = try? JSONEncoder().encode(data) {
            UserDefaults.standard.set(raw, forKey: Self.key)
        }
        AudioManager.shared.apply(data.settings)
    }

    var totalStars: Int { data.stars.values.reduce(0, +) }

    /// Prochain niveau de campagne à jouer.
    var nextCampaignIndex: Int {
        min(data.unlocked, LevelCatalog.campaign.count) - 1
    }

    func level(of kind: UpgradeKind) -> Int {
        data.upgrades[kind.rawValue] ?? 0
    }

    func canBuy(_ kind: UpgradeKind) -> Bool {
        let current = level(of: kind)
        return current < UpgradeKind.maxPermanent && data.shards >= UpgradeKind.cost(forLevel: current)
    }

    func buy(_ kind: UpgradeKind) {
        guard canBuy(kind) else { return }
        let current = level(of: kind)
        var copy = data
        copy.shards -= UpgradeKind.cost(forLevel: current)
        copy.upgrades[kind.rawValue] = current + 1
        data = copy
    }

    func resetProgress() {
        var fresh = SaveData()
        fresh.settings = data.settings
        data = fresh
    }
}
