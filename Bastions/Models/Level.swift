import CoreGraphics
import Foundation

enum Ground: String { case grass, sand, snow, rock, lava }
enum Weather: String { case clear, rain, snow, embers, petals, fireflies, ash }
enum Orb: String { case none, sun, moon, eclipse }

/// Décor d'un niveau : couleurs du ciel et de l'île, sol, météo et astre.
struct SkyTheme {
    var name: String
    var top: UInt32
    var mid: UInt32
    var bottom: UInt32
    var island: UInt32
    var cliff: UInt32
    var cloud: UInt32
    var stars = false
    var ground = Ground.grass
    var weather = Weather.clear
    var orb = Orb.none

    /// Identifiant du rendu : deux variantes d'un même décor ne partagent pas leurs textures.
    var key: String { "\(name)-\(weather.rawValue)-\(orb.rawValue)" }

    /// Même palette, autre ambiance : sert à ce que deux niveaux ne se ressemblent jamais.
    func variant(_ weather: Weather, _ orb: Orb) -> SkyTheme {
        var copy = self
        copy.weather = weather
        copy.orb = orb
        return copy
    }

    static let all: [SkyTheme] = [
        SkyTheme(name: "Aube dorée", top: 0x2B3A8C, mid: 0xE98A7B, bottom: 0xFFD9A0, island: 0x5FB58C, cliff: 0x7A5C4A, cloud: 0xFFE9D6, orb: .sun),
        SkyTheme(name: "Azur", top: 0x1A4FA8, mid: 0x3FA9D9, bottom: 0xBFF0EC, island: 0x6CC58A, cliff: 0x6B5A7A, cloud: 0xFFFFFF, orb: .sun),
        SkyTheme(name: "Crépuscule", top: 0x1B1446, mid: 0x7B3FA0, bottom: 0xFF8A65, island: 0x4FA39A, cliff: 0x5A3F66, cloud: 0xFFC2B0, orb: .sun),
        SkyTheme(name: "Nuit profonde", top: 0x050818, mid: 0x0F1B4D, bottom: 0x25357A, island: 0x3C7F8C, cliff: 0x2E2B55, cloud: 0x6E7BC4, stars: true, orb: .moon),
        SkyTheme(name: "Orage", top: 0x1C2333, mid: 0x3B4A63, bottom: 0x7C8AA0, island: 0x5C8F7A, cliff: 0x4A4658, cloud: 0x9AA7BD, weather: .rain),
        SkyTheme(name: "Aurore boréale", top: 0x0A1238, mid: 0x1F6F8B, bottom: 0x7EF0C9, island: 0x58B0A0, cliff: 0x3D3A6B, cloud: 0xB8F5E4, stars: true),
        SkyTheme(name: "Braise", top: 0x2A0A12, mid: 0x9C2F2A, bottom: 0xFFB25C, island: 0x8C9A5A, cliff: 0x4A2E2A, cloud: 0xFFC9A0, ground: .rock, weather: .embers),
        SkyTheme(name: "Givre", top: 0x16305E, mid: 0x6FA8D8, bottom: 0xEAF6FF, island: 0x8FC7CF, cliff: 0x5F7896, cloud: 0xFFFFFF, ground: .snow, weather: .snow),
        SkyTheme(name: "Éclipse", top: 0x07030F, mid: 0x3A1456, bottom: 0xC2496B, island: 0x5E7FA8, cliff: 0x33264D, cloud: 0x9C6FB8, stars: true, orb: .eclipse),
        SkyTheme(name: "Désert", top: 0x2C6FB0, mid: 0xF2C078, bottom: 0xFFE8B8, island: 0xE0BC7A, cliff: 0x9C6B45, cloud: 0xFFF3DC, ground: .sand, orb: .sun),
        SkyTheme(name: "Lagon", top: 0x0E6BA8, mid: 0x39C6D6, bottom: 0xD6FFF2, island: 0xEAD9A6, cliff: 0x4E8C8A, cloud: 0xFFFFFF, ground: .sand, orb: .sun),
        SkyTheme(name: "Volcan", top: 0x120609, mid: 0x5A1A14, bottom: 0xE8552E, island: 0x5A5156, cliff: 0x231A1E, cloud: 0x7A4A44, ground: .lava, weather: .embers),
        SkyTheme(name: "Cerisiers", top: 0x5B4B9A, mid: 0xF29CB7, bottom: 0xFFE3E8, island: 0x7FC489, cliff: 0x7A5C6E, cloud: 0xFFF0F4, weather: .petals),
        SkyTheme(name: "Marais", top: 0x14261F, mid: 0x3F6B52, bottom: 0xA9C29A, island: 0x55764A, cliff: 0x3A3A2A, cloud: 0x9DB59A, weather: .fireflies),
        SkyTheme(name: "Cendres", top: 0x23242B, mid: 0x6A6670, bottom: 0xC9C0B8, island: 0x8A8782, cliff: 0x45424A, cloud: 0xD8D2CC, ground: .rock, weather: .ash)
    ]
}

/// Île du joueur : une ellipse au bord irrégulier, éventuellement percée de gouffres.
struct IslandShape {
    var cx = 6.5
    var cy = 5.5
    var rx = 6.4
    var ry = 5.5
    var phase = 0.4
    var holes: [Cell] = []

    func landCells() -> Set<Cell> {
        var out = Set<Cell>()
        let blocked = Set(holes)
        for c in 0...Board.maxLandColumn {
            for r in 0..<Board.rows {
                let cell = Cell(c, r)
                if blocked.contains(cell) { continue }
                let dx = (Double(c) + 0.5 - cx) / rx
                let dy = (Double(r) + 0.5 - cy) / ry
                let theta = atan2(dy, dx)
                let edge = 1 + 0.07 * sin(3 * theta + phase) + 0.04 * sin(5 * theta + 2 * phase)
                if sqrt(dx * dx + dy * dy) <= edge {
                    out.insert(cell)
                }
            }
        }
        return out
    }
}

struct LevelDefinition {
    var name: String
    var objective: String
    var lesson: String
    var difficulty: Int
    var theme: SkyTheme
    var island = IslandShape()
    var crystal = Cell(6, 5)
    var ringHalfWidth = 3
    var ringHalfHeight = 2
    var gaps = 2
    var gapCells: [Cell] = []
    var cannons: [Cell] = [Cell(8, 6), Cell(8, 4)]
    /// Canons avancés, à enclore soi-même pour gagner de la puissance de feu.
    var outposts: [Cell] = []
    var buildTime = 30.0
    var repairTime = 22.0
    var pieceTier = 1
    var reserve = 6
    var wind = 0.0
    var waves: [WaveDefinition] = []
    var endless = false
    var seed: UInt64 = 1
    var openingPieces: [PieceShape] = []
    /// Aucun rempart au départ : toute l'enceinte est à bâtir.
    var bare = false
    /// Vitesse de rotation du vent pendant le siège, en radians par seconde.
    var windTurn = 0.0
    /// Château ennemi : plan du rempart, style, rangée et résistance du donjon.
    var castlePlan = CastlePlan.square
    var castleStyle = 0
    var castleRow = 5
    var keepHP = 24
    var castleWallHP = 2
    /// Murs que l'ennemi rebâtit entre deux vagues.
    var castleRepair = 1
    /// Secondes entre deux tirs du donjon.
    var keepInterval = 9.0
    /// Pierre du château du joueur. `cutCorners` : rempart de départ aux angles coupés.
    /// `towers` : une tour d'angle à chaque coin, hors de l'enceinte.
    var playerStyle = 0
    var cutCorners = false
    var towers = false

    var totalWaves: Int? { endless ? nil : waves.count }

    func wave(_ index: Int) -> WaveDefinition {
        if !endless, waves.indices.contains(index) {
            return waves[index]
        }
        if !endless, var last = waves.last {
            // Assaut final : le château tient encore après la dernière vague prévue. Elle
            // revient, sans Colosse, jusqu'à ce que l'un des deux châteaux tombe.
            last.duration = min(last.duration, 46)
            last.spawns = last.spawns.map { spawn in
                var copy = spawn
                if copy.kind == .colossus {
                    copy.kind = .catapult
                    copy.armored = true
                }
                copy.delay = min(copy.delay, 16)
                return copy
            }
            return last
        }
        return WaveGenerator.make(index: index, seed: seed)
    }

    /// Un canon avancé n'est retenu que s'il peut réellement être entouré de murs.
    func validOutposts(land: Set<Cell>) -> [Cell] {
        let ring = Set(ringCells())
        return outposts.filter { cell in
            land.contains(cell) && !ring.contains(cell) && !cannons.contains(cell)
                && cell != crystal && cell.neighbors4.allSatisfy { land.contains($0) }
        }
    }

    /// Château numéro `number` de la partie. Le premier est celui du niveau ; en survie et à
    /// deux, chaque château rasé est remplacé par un autre, tiré de la graine.
    func castleSpec(number: Int) -> CastleSpec {
        guard number > 0 else {
            return CastleSpec(seed: seed, plan: castlePlan.rawValue, style: castleStyle, row: castleRow)
        }
        var rng = SeededRNG(seed: seed &+ UInt64(number) &* 104_729)
        let plan = (castlePlan.rawValue + 1 + rng.int(CastlePlan.allCases.count - 1)) % CastlePlan.allCases.count
        return CastleSpec(seed: rng.next(), plan: plan, style: castleStyle + number, row: 4 + rng.int(3))
    }

    /// Anneau rectangulaire autour du cristal, parcouru dans l'ordre.
    func ringCells() -> [Cell] {
        let x0 = crystal.c - ringHalfWidth, x1 = crystal.c + ringHalfWidth
        let y0 = crystal.r - ringHalfHeight, y1 = crystal.r + ringHalfHeight
        var out: [Cell] = []
        for c in x0...x1 { out.append(Cell(c, y0)) }
        for r in (y0 + 1)...y1 { out.append(Cell(x1, r)) }
        for c in stride(from: x1 - 1, through: x0, by: -1) { out.append(Cell(c, y1)) }
        for r in stride(from: y1 - 1, through: y0 + 1, by: -1) { out.append(Cell(x0, r)) }
        if cutCorners {
            // Deux murs en diagonale ferment l'enceinte : les quatre angles sont superflus.
            out.removeAll { ($0.c == x0 || $0.c == x1) && ($0.r == y0 || $0.r == y1) }
        }
        return out
    }

    /// Rempart de départ : l'anneau, moins quelques brèches à refermer.
    func initialWalls(hp: Int, land: Set<Cell>) -> [Cell: Int] {
        if bare { return [:] }
        let ring = ringCells()
        var removed = Set(gapCells)
        if gapCells.isEmpty {
            var rng = SeededRNG(seed: seed)
            for _ in 0..<gaps {
                let i = rng.int(ring.count)
                removed.insert(ring[i])
                removed.insert(ring[(i + 1) % ring.count])
            }
        }
        var walls: [Cell: Int] = [:]
        for cell in ring where land.contains(cell) && !removed.contains(cell) {
            walls[cell] = hp
        }
        if towers {
            // Tours d'angle : elles ne ferment rien, mais donnent au château une autre silhouette.
            let x0 = crystal.c - ringHalfWidth - 1, x1 = crystal.c + ringHalfWidth + 1
            let y0 = crystal.r - ringHalfHeight - 1, y1 = crystal.r + ringHalfHeight + 1
            for cell in [Cell(x0, y0), Cell(x1, y0), Cell(x0, y1), Cell(x1, y1)]
            where land.contains(cell) && !cannons.contains(cell) && !outposts.contains(cell) {
                walls[cell] = hp
            }
        }
        return walls
    }
}

/// Vagues procédurales pour la survie et le défi du jour.
enum WaveGenerator {
    static func make(index: Int, seed: UInt64) -> WaveDefinition {
        var rng = SeededRNG(seed: seed &+ UInt64(index + 1) &* 7919)
        let count = min(2 + (index * 2) / 3, 9)
        var kinds: [EnemyKind] = [.catapult]
        if index >= 1 { kinds.append(.ballista) }
        if index >= 2 { kinds.append(.ram) }
        if index >= 3 { kinds.append(.airship) }
        if index >= 4 { kinds.append(.sapper) }
        let armoredChance = min(max(Double(index - 3) * 0.1, 0), 0.6)

        var freeSlots = Array(0..<Board.slotCount)
        var spawns: [SpawnSpec] = []
        for i in 0..<count {
            var kind = i == 0 ? EnemyKind.catapult : kinds[rng.int(kinds.count)]
            if kind.isStationary && freeSlots.isEmpty {
                kind = rng.chance(0.5) ? .ram : .airship
            }
            let slot = kind.isStationary ? freeSlots.remove(at: rng.int(freeSlots.count)) : rng.int(3)
            let delay = i == 0 ? 0 : Double(i) * 2.6 + rng.range(0...2)
            spawns.append(SpawnSpec(kind: kind, slot: slot, delay: delay, armored: rng.chance(armoredChance)))
        }
        // Toutes les cinq vagues, un Colosse prend l'îlot central.
        if index % 5 == 4 {
            spawns.removeAll { $0.kind.isStationary && $0.slot == 1 }
            spawns.append(.boss(at: 4))
        }
        return WaveDefinition(duration: 34 + Double(min(index, 6)) * 2, spawns: spawns)
    }
}
