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
    /// 0 facile, 1 normal, 2 difficile. Optionnels : ajoutés après la première version.
    var difficulty: Int?
    var largeUI: Bool?
    var colorCues: Bool?
}

/// Réglage de difficulté appliqué aux parties en solo.
struct Tuning {
    var enemyPace: Double
    var crystalDamage: Double
    var buildBonus: Double
    var score: Double

    static let normal = Tuning(enemyPace: 1, crystalDamage: 1, buildBonus: 0, score: 1)

    static func level(_ value: Int) -> Tuning {
        switch value {
        case 0: return Tuning(enemyPace: 1.25, crystalDamage: 0.75, buildBonus: 6, score: 0.8)
        case 2: return Tuning(enemyPace: 0.85, crystalDamage: 1.25, buildBonus: -4, score: 1.3)
        default: return .normal
        }
    }
}

struct PlayerStats: Codable {
    var enemies = 0
    var wins = 0
    var flawless = 0
    var survivalWaves = 0
    var duoWins = 0
    var bosses = 0
}

struct Achievement: Identifiable {
    let id: String
    let title: String
    let detail: String
    let icon: String
    let isEarned: (SaveData) -> Bool

    static let reward = 25

    static let all: [Achievement] = [
        Achievement(id: "first_win", title: L("Première victoire"), detail: L("Gagne un niveau de campagne."), icon: "flag.checkered") { ($0.stats?.wins ?? 0) >= 1 },
        Achievement(id: "three_stars", title: L("Sans faute"), detail: L("Obtiens 3 étoiles sur un niveau."), icon: "star.fill") { $0.stars.values.contains(3) },
        Achievement(id: "flawless", title: L("Cristal intact"), detail: L("Gagne un niveau sans que le cristal soit touché."), icon: "diamond.fill") { ($0.stats?.flawless ?? 0) >= 1 },
        Achievement(id: "half", title: L("Vétéran"), detail: L("Termine 15 niveaux de campagne."), icon: "map.fill") { $0.stars.count >= 15 },
        Achievement(id: "all", title: L("Maître des sièges"), detail: L("Termine les 30 niveaux de campagne."), icon: "crown.fill") { $0.stars.count >= LevelCatalog.campaign.count },
        Achievement(id: "stars30", title: L("Constellation"), detail: L("Cumule 30 étoiles."), icon: "sparkles") { $0.stars.values.reduce(0, +) >= 30 },
        Achievement(id: "d100", title: L("Artilleur"), detail: L("Détruis 100 engins de siège."), icon: "scope") { ($0.stats?.enemies ?? 0) >= 100 },
        Achievement(id: "d500", title: L("Fléau des machines"), detail: L("Détruis 500 engins de siège."), icon: "flame.fill") { ($0.stats?.enemies ?? 0) >= 500 },
        Achievement(id: "boss", title: L("Tombeur de colosse"), detail: L("Détruis un Colosse."), icon: "bolt.shield.fill") { ($0.stats?.bosses ?? 0) >= 1 },
        Achievement(id: "surv5", title: L("Tenace"), detail: L("Repousse 5 vagues en survie."), icon: "infinity") { ($0.stats?.survivalWaves ?? 0) >= 5 },
        Achievement(id: "surv10", title: L("Inébranlable"), detail: L("Repousse 10 vagues en survie."), icon: "shield.fill") { ($0.stats?.survivalWaves ?? 0) >= 10 },
        Achievement(id: "daily3", title: L("Habitué"), detail: L("Joue le défi du jour 3 jours de suite."), icon: "calendar") { ($0.dailyStreak ?? 0) >= 3 },
        Achievement(id: "daily7", title: L("Fidèle"), detail: L("Joue le défi du jour 7 jours de suite."), icon: "calendar.badge.checkmark") { ($0.dailyStreak ?? 0) >= 7 },
        Achievement(id: "upg6", title: L("Ingénieur"), detail: L("Achète 6 améliorations."), icon: "arrow.up.circle.fill") { $0.upgrades.values.reduce(0, +) >= 6 },
        Achievement(id: "maxed", title: L("Perfectionniste"), detail: L("Monte une amélioration au maximum."), icon: "checkmark.seal.fill") { $0.upgrades.values.contains { $0 >= UpgradeKind.maxPermanent } },
        Achievement(id: "duo", title: L("Frères d’armes"), detail: L("Gagne une partie à deux."), icon: "person.2.fill") { ($0.stats?.duoWins ?? 0) >= 1 }
    ]
}

enum GameMode: Codable, Hashable {
    case campaign(Int)
    case survival
    case daily(String)
    /// Deux joueurs : la graine partagée garantit les mêmes vagues sur les deux appareils.
    case duel(UInt64)
    case alliance(UInt64)
    /// Citadelle commune : un seul rempart, simulé par l'hôte et défendu à deux.
    case shared(UInt64)

    var isShared: Bool {
        if case .shared = self { return true }
        return false
    }

    var isDuel: Bool {
        if case .duel = self { return true }
        return false
    }

    var isMultiplayer: Bool {
        switch self {
        case .duel, .alliance, .shared: return true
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
        case .shared(let seed):
            return LevelCatalog.multiplayer(seed: seed, endless: false, shared: true)
        }
    }

    var title: String {
        switch self {
        case .campaign(let index): return L("Niveau %lld — %@", index + 1, level.name)
        case .survival: return L("Survie")
        case .daily: return L("Défi du jour")
        case .duel: return L("Duel — 1 contre 1")
        case .alliance: return L("Alliance — 2 contre l’ordinateur")
        case .shared: return L("Citadelle commune")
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
    /// Château ennemi et tirage du décor (absents des sauvegardes plus anciennes).
    var castle: CastleSave?
    var variant: UInt64?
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
    // Optionnels : ajoutés après la première version, absents des anciennes sauvegardes.
    var stats: PlayerStats?
    var achievements: [String]?
    var dailyStreak: Int?
    var lastDailyKey: String?
}

/// Progression et réglages, enregistrés localement en JSON dans UserDefaults.
final class ProgressStore: ObservableObject {
    static let shared = ProgressStore()
    private static let key = "bastions.save.v1"

    @Published var data: SaveData {
        didSet { persist() }
    }
    /// Succès tout juste obtenus, à annoncer à l'écran.
    @Published var freshAchievements: [Achievement] = []

    private let cloud = NSUbiquitousKeyValueStore.default
    private var cloudObserver: NSObjectProtocol?

    private init() {
        if let raw = UserDefaults.standard.data(forKey: Self.key),
           let decoded = try? JSONDecoder().decode(SaveData.self, from: raw) {
            data = decoded
        } else {
            data = SaveData()
        }
        // iCloud : sans compte ou sans la capacité activée, ces appels restent sans effet.
        cloudObserver = NotificationCenter.default.addObserver(
            forName: NSUbiquitousKeyValueStore.didChangeExternallyNotification, object: cloud, queue: .main
        ) { [weak self] _ in self?.mergeFromCloud() }
        cloud.synchronize()
        mergeFromCloud()
    }

    private func persist() {
        if let raw = try? JSONEncoder().encode(data) {
            UserDefaults.standard.set(raw, forKey: Self.key)
        }
        // La partie en cours reste propre à l'appareil : seule la progression voyage.
        var portable = data
        portable.savedGame = nil
        if let raw = try? JSONEncoder().encode(portable) {
            cloud.set(raw, forKey: Self.key)
        }
        AudioManager.shared.apply(data.settings)
    }

    /// Fusion sans perte : pour chaque valeur, on garde la plus avancée des deux appareils.
    private func mergeFromCloud() {
        guard let raw = cloud.data(forKey: Self.key),
              let remote = try? JSONDecoder().decode(SaveData.self, from: raw) else { return }
        var merged = data
        merged.unlocked = max(merged.unlocked, remote.unlocked)
        merged.stars.merge(remote.stars) { max($0, $1) }
        merged.bestScores.merge(remote.bestScores) { max($0, $1) }
        merged.survivalBest = max(merged.survivalBest, remote.survivalBest)
        merged.shards = max(merged.shards, remote.shards)
        merged.upgrades.merge(remote.upgrades) { max($0, $1) }
        merged.tutorialDone = merged.tutorialDone || remote.tutorialDone
        merged.achievements = Array(Set(merged.achievements ?? []).union(remote.achievements ?? [])).sorted()
        var stats = merged.stats ?? PlayerStats()
        if let other = remote.stats {
            stats.enemies = max(stats.enemies, other.enemies)
            stats.wins = max(stats.wins, other.wins)
            stats.flawless = max(stats.flawless, other.flawless)
            stats.survivalWaves = max(stats.survivalWaves, other.survivalWaves)
            stats.duoWins = max(stats.duoWins, other.duoWins)
            stats.bosses = max(stats.bosses, other.bosses)
        }
        merged.stats = stats
        let changed = (try? JSONEncoder().encode(merged)) != (try? JSONEncoder().encode(data))
        if changed { data = merged }
    }

    /// Attribue les succès nouvellement mérités et leur récompense.
    func awardAchievements(in data: inout SaveData) {
        var owned = Set(data.achievements ?? [])
        var fresh: [Achievement] = []
        for achievement in Achievement.all where !owned.contains(achievement.id) && achievement.isEarned(data) {
            owned.insert(achievement.id)
            fresh.append(achievement)
            data.shards += Achievement.reward
            GameCenter.shared.report(achievement.id)
        }
        guard !fresh.isEmpty else { return }
        data.achievements = owned.sorted()
        DispatchQueue.main.async { self.freshAchievements.append(contentsOf: fresh) }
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
        awardAchievements(in: &copy)
        data = copy
    }

    func resetProgress() {
        var fresh = SaveData()
        fresh.settings = data.settings
        data = fresh
    }
}
