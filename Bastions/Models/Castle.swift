import CoreGraphics
import Foundation

/// Apparence d'un château : pierre, liseré, bannière et silhouette du donjon.
struct CastleStyle {
    var name: String
    var light: UInt32
    var dark: UInt32
    var trim: UInt32
    var banner: UInt32
    /// Silhouette du donjon vu de dessus : 0 rond, 1 carré à tourelles, 2 hexagonal, 3 en étoile.
    var keep = 0

    /// Châteaux ennemis. Les noms sont affichés sur la carte de campagne.
    static let enemy: [CastleStyle] = [
        CastleStyle(name: "Bastille écarlate", light: 0xD08A80, dark: 0x6E2F33, trim: 0x3A1418, banner: 0xFF6B5E, keep: 1),
        CastleStyle(name: "Fort de basalte", light: 0x8A8DA3, dark: 0x2E3044, trim: 0x12131F, banner: 0xFF9A3D, keep: 0),
        CastleStyle(name: "Citadelle d’ivoire", light: 0xF1E7D2, dark: 0xA8946F, trim: 0x5A4A2E, banner: 0xC0392B, keep: 2),
        CastleStyle(name: "Donjon de cuivre", light: 0xE6A878, dark: 0x8A4A26, trim: 0x40200F, banner: 0xFFD23F, keep: 3),
        CastleStyle(name: "Forteresse de jade", light: 0x9AD6B2, dark: 0x2F6B50, trim: 0x123526, banner: 0xFF5E8A, keep: 2),
        CastleStyle(name: "Tour d’obsidienne", light: 0x7A69A0, dark: 0x241A3D, trim: 0x0C0818, banner: 0xD84BFF, keep: 3),
        CastleStyle(name: "Rempart d’ambre", light: 0xF6CF7A, dark: 0xA86E1E, trim: 0x4A2C08, banner: 0xE0452F, keep: 1),
        CastleStyle(name: "Bastion de givre", light: 0xDDF1FA, dark: 0x7FA3BF, trim: 0x2C4A63, banner: 0xFF6B5E, keep: 0)
    ]

    /// Pierre du château du joueur : elle change d'un niveau à l'autre.
    static let player: [CastleStyle] = [
        CastleStyle(name: "Granit bleu", light: 0xC7CFE2, dark: 0x6F7B96, trim: 0x2A3150, banner: 0x2ED3C6),
        CastleStyle(name: "Grès doré", light: 0xEBD9A8, dark: 0xA88A52, trim: 0x4A3A1C, banner: 0x2ED3C6),
        CastleStyle(name: "Marbre blanc", light: 0xF4F6FB, dark: 0xA9B4C8, trim: 0x46506A, banner: 0x2ED3C6),
        CastleStyle(name: "Pierre de lune", light: 0xB9C4F0, dark: 0x5A62A8, trim: 0x23285A, banner: 0x2ED3C6),
        CastleStyle(name: "Brique rose", light: 0xE8B4A8, dark: 0xA0645C, trim: 0x4A2622, banner: 0x2ED3C6),
        CastleStyle(name: "Pierre de mousse", light: 0xBFD8B4, dark: 0x64875E, trim: 0x24402A, banner: 0x2ED3C6)
    ]
}

/// Plan du rempart ennemi autour de son donjon.
enum CastlePlan: Int, CaseIterable, Codable {
    case square, wide, tall, diamond, octagon, great, double, bastions
}

/// Ce qu'il faut pour reconstruire un château à l'identique (sauvegarde, partie à deux).
struct CastleSpec: Codable, Equatable {
    var seed: UInt64
    var plan: Int
    var style: Int
    /// Rangée du donjon.
    var row: Int
}

/// État du château ennemi, enregistré avec la partie.
struct CastleSave: Codable {
    var spec: CastleSpec
    var number: Int
    var walls: [Cell: Int]
    var keepHP: Int
    var keepMax: Int
    var keepTimer: Double
}

/// Château ennemi : une île en face de celle du joueur, un donjon, un rempart et les
/// emplacements où il déploie ses engins de siège.
struct EnemyCastle {
    static let firstColumn = 14
    static let keepColumn = 17

    let spec: CastleSpec
    let keep: Cell
    let land: Set<Cell>
    let walls: [Cell]
    let interior: Set<Cell>
    let slots: [Cell]

    var style: CastleStyle { CastleStyle.enemy[spec.style % CastleStyle.enemy.count] }

    private static func inRegion(_ cell: Cell) -> Bool {
        cell.c >= firstColumn && cell.c < Board.cols && cell.r >= 0 && cell.r < Board.rows
    }

    private static func rect(_ k: Cell, _ hw: Int, _ hh: Int) -> Set<Cell> {
        var out = Set<Cell>()
        for dc in -hw...hw {
            for dr in -hh...hh { out.insert(Cell(k.c + dc, k.r + dr)) }
        }
        return out
    }

    /// Cases qui bordent une zone : avec les diagonales (angles pleins) ou sans (angles coupés).
    private static func border(_ zone: Set<Cell>, diagonals: Bool) -> Set<Cell> {
        var out = Set<Cell>()
        for cell in zone {
            for neighbor in diagonals ? cell.neighbors8 : cell.neighbors4 where !zone.contains(neighbor) {
                out.insert(neighbor)
            }
        }
        return out
    }

    init(spec: CastleSpec) {
        self.spec = spec
        let k = Cell(EnemyCastle.keepColumn, min(max(spec.row, 4), 6))
        keep = k
        let plan = CastlePlan(rawValue: spec.plan) ?? .square

        var inside: Set<Cell>
        var ring: Set<Cell>
        switch plan {
        case .square:
            inside = [k]
            ring = EnemyCastle.border(inside, diagonals: true)
        case .wide:
            inside = EnemyCastle.rect(k, 1, 0)
            ring = EnemyCastle.border(inside, diagonals: true)
        case .tall:
            inside = EnemyCastle.rect(k, 0, 1)
            ring = EnemyCastle.border(inside, diagonals: true)
        case .diamond:
            inside = Set(k.neighbors4 + [k])
            ring = EnemyCastle.border(inside, diagonals: false)
        case .octagon:
            inside = EnemyCastle.rect(k, 1, 1)
            ring = EnemyCastle.border(inside, diagonals: false)
        case .great:
            inside = EnemyCastle.rect(k, 1, 1)
            ring = EnemyCastle.border(inside, diagonals: true)
        case .double:
            // Deux enceintes : il faut percer l'une puis l'autre.
            let core = EnemyCastle.rect(k, 1, 1)
            ring = EnemyCastle.border([k], diagonals: true).union(EnemyCastle.border(core, diagonals: false))
            inside = core.subtracting(ring)
        case .bastions:
            inside = EnemyCastle.rect(k, 0, 1)
            ring = EnemyCastle.border(inside, diagonals: true)
            for (dc, dr) in [(-2, 3), (2, 3), (-2, -3), (2, -3)] { ring.insert(Cell(k.c + dc, k.r + dr)) }
        }
        ring = ring.filter(EnemyCastle.inRegion)
        interior = inside
        walls = ring.sorted { ($0.c, $0.r) < ($1.c, $1.r) }

        // Emplacements des engins : devant le château d'abord, puis sur ses flancs.
        let occupied = inside.union(ring)
        let wishes = [(15, 4), (14, 0), (15, -4), (18, 4), (14, 2), (18, -4), (14, -2), (19, 3)]
        var chosen: [Cell] = []
        for wish in wishes {
            let goal = Cell(wish.0, min(max(k.r + wish.1, 0), Board.rows - 1))
            var best: Cell?
            var bestScore = Int.max
            for spacing in [2, 1] where best == nil {
                for c in EnemyCastle.firstColumn..<Board.cols {
                    for r in 0..<Board.rows {
                        let cell = Cell(c, r)
                        if occupied.contains(cell) { continue }
                        if chosen.contains(where: { max(abs($0.c - c), abs($0.r - r)) < spacing }) { continue }
                        let score = (c - goal.c) * (c - goal.c) + (r - goal.r) * (r - goal.r)
                        if score < bestScore {
                            bestScore = score
                            best = cell
                        }
                    }
                }
            }
            chosen.append(best ?? goal)
        }
        slots = chosen

        // L'île : une ellipse irrégulière, élargie pour porter tout le rempart et les engins.
        var ground = Set<Cell>()
        let phase = Double(spec.seed % 628) / 100
        for c in EnemyCastle.firstColumn..<Board.cols {
            for r in 0..<Board.rows {
                let dx = (Double(c) + 0.5 - 17.3) / 3.4
                let dy = (Double(r) - Double(k.r)) / 4.7
                let theta = atan2(dy, dx)
                let edge = 1 + 0.08 * sin(3 * theta + phase) + 0.05 * sin(5 * theta + 2 * phase)
                if sqrt(dx * dx + dy * dy) <= edge { ground.insert(Cell(c, r)) }
            }
        }
        ground.formUnion(occupied)
        ground.formUnion(EnemyCastle.border(occupied, diagonals: true).filter(EnemyCastle.inRegion))
        ground.formUnion(chosen)
        land = ground
    }

    /// Mur ennemi le plus rentable à viser : le plus abîmé parmi ceux qui ferment l'enceinte.
    func weakestWall(in standing: [Cell: Int]) -> Cell? {
        walls.filter { standing[$0] != nil }
            .min { (standing[$0] ?? 0, $0.c, $0.r) < (standing[$1] ?? 0, $1.c, $1.r) }
    }
}
