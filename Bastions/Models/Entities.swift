import CoreGraphics
import Foundation

enum EnemyKind: String, Codable, CaseIterable {
    case catapult, ballista, ram, airship, sapper, colossus

    var name: String {
        switch self {
        case .catapult: return L("Catapulte")
        case .ballista: return L("Baliste")
        case .ram: return L("Bélier")
        case .airship: return L("Dirigeable")
        case .sapper: return L("Sapeur")
        case .colossus: return L("Colosse")
        }
    }

    var baseHP: Int {
        switch self {
        case .catapult, .ram: return 6
        case .ballista, .airship: return 4
        case .sapper: return 2
        case .colossus: return 32
        }
    }

    var score: Int {
        switch self {
        case .catapult: return 100
        case .ballista: return 80
        case .ram: return 120
        case .airship: return 150
        case .sapper: return 90
        case .colossus: return 600
        }
    }

    /// Rayon de touche, en cases.
    var radius: Double {
        switch self {
        case .airship: return 0.7
        case .colossus: return 1.0
        default: return 0.55
        }
    }

    var isStationary: Bool { self == .catapult || self == .ballista || self == .colossus }
}

struct SpawnSpec: Codable {
    var kind: EnemyKind
    /// Îlot pour les engins fixes, couloir d'approche pour les béliers et dirigeables.
    var slot: Int
    var delay: Double
    var armored: Bool

    static func cat(_ slot: Int, at delay: Double = 0, armored: Bool = false) -> SpawnSpec {
        SpawnSpec(kind: .catapult, slot: slot, delay: delay, armored: armored)
    }

    static func bal(_ slot: Int, at delay: Double = 0, armored: Bool = false) -> SpawnSpec {
        SpawnSpec(kind: .ballista, slot: slot, delay: delay, armored: armored)
    }

    static func ram(_ lane: Int, at delay: Double = 0, armored: Bool = false) -> SpawnSpec {
        SpawnSpec(kind: .ram, slot: lane, delay: delay, armored: armored)
    }

    static func air(_ lane: Int, at delay: Double = 0, armored: Bool = false) -> SpawnSpec {
        SpawnSpec(kind: .airship, slot: lane, delay: delay, armored: armored)
    }

    static func sap(_ lane: Int, at delay: Double = 0) -> SpawnSpec {
        SpawnSpec(kind: .sapper, slot: lane, delay: delay, armored: false)
    }

    /// Le Colosse occupe l'îlot central, sauf quand ils sont deux.
    static func boss(_ slot: Int = 1, at delay: Double = 0) -> SpawnSpec {
        SpawnSpec(kind: .colossus, slot: slot, delay: delay, armored: false)
    }
}

struct WaveDefinition {
    var duration: Double
    var spawns: [SpawnSpec]
}

struct Enemy: Codable {
    var id: Int
    var kind: EnemyKind
    var armored: Bool
    var hp: Int
    var maxHP: Int
    /// Position en unités de case.
    var pos: CGPoint
    var heading: CGFloat = .pi
    var timer = 0.0
    var attackTimer = 0.0
    var flash = 0.0
    var path: [Cell] = []
    var arrived = false
    var home = CGPoint.zero
    var alt = CGPoint.zero
    var towardAlt = false
    /// Secondes d'attente au pied du château ennemi avant de charger.
    var hold: Double?
}

struct Cannon: Codable {
    static let maxHP = 3
    static let reload = 2.4

    var id: Int
    var cell: Cell
    var hp = Cannon.maxHP
    var cooldown = 0.0
    var angle: CGFloat = 0
    /// Canon avancé, hors du rempart de départ : il ne tire que s'il a été enclos de murs.
    var outpost = false
    var armed = true

    var isAlive: Bool { hp > 0 }
    var isUsable: Bool { hp > 0 && armed }
}

enum ProjectileKind: String, Codable {
    case shell, fragment, boulder, bolt, bomb

    var isPlayer: Bool { self == .shell || self == .fragment }

    var crystalDamage: Int {
        switch self {
        case .boulder: return 10
        case .bolt: return 5
        case .bomb: return 8
        default: return 0
        }
    }
}

struct Projectile: Codable {
    var id: Int
    var kind: ProjectileKind
    var from: CGPoint
    var to: CGPoint
    var duration: Double
    var damage: Int
    /// Hauteur maximale de la cloche, en cases (sert au rendu en fausse perspective).
    var arc: Double
    var elapsed = 0.0

    var progress: Double { min(max(elapsed / duration, 0), 1) }
}

struct CannonStatus: Equatable, Identifiable {
    var id: Int
    var alive: Bool
    var ready: Bool
    var armed: Bool
}

enum ExplosionStyle: String, Codable {
    case playerHit, playerMiss, enemyHit, dust
}

enum TextTone: String, Codable {
    case good, bad, neutral
}

/// Événements ponctuels que la scène transforme en effets visuels.
/// Codable : en citadelle commune, l'hôte les transmet à l'invité.
enum GameEvent: Codable {
    case wallsPlaced([Cell])
    case wallHit(Cell)
    case wallDestroyed(Cell)
    case wallRepaired(Cell)
    case invalid([Cell])
    case cannonFired(Int)
    case cannonHit(Int)
    case explosion(CGPoint, ExplosionStyle)
    case enemyDestroyed(CGPoint, EnemyKind)
    case enemiesRetreat
    case crystalHit
    case shieldHit
    case text(String, CGPoint, TextTone)
    case enemyWallHit(Cell)
    case enemyWallDestroyed(Cell)
    case enemyWallRepaired(Cell)
    case keepHit
    case keepShield
    case keepDestroyed
}
