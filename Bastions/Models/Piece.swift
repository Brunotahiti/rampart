import Foundation

enum PieceShape: String, Codable, CaseIterable {
    case dot, duo, bar3, corner, bar4, hook, crook, tee, zig, arch, plus, stair

    var base: [(Int, Int)] {
        switch self {
        case .dot: return [(0, 0)]
        case .duo: return [(0, 0), (1, 0)]
        case .bar3: return [(0, 0), (1, 0), (2, 0)]
        case .corner: return [(0, 0), (1, 0), (0, 1)]
        case .bar4: return [(0, 0), (1, 0), (2, 0), (3, 0)]
        case .hook: return [(0, 0), (1, 0), (2, 0), (2, 1)]
        case .crook: return [(0, 0), (1, 0), (2, 0), (0, 1)]
        case .tee: return [(0, 0), (1, 0), (2, 0), (1, 1)]
        case .zig: return [(0, 0), (1, 0), (1, 1), (2, 1)]
        case .arch: return [(0, 0), (2, 0), (0, 1), (1, 1), (2, 1)]
        case .plus: return [(1, 0), (0, 1), (1, 1), (2, 1), (1, 2)]
        case .stair: return [(0, 0), (1, 0), (1, 1), (2, 1), (2, 2)]
        }
    }

    /// Palier d'introduction : les niveaux débutants ne proposent que les petites pièces.
    var tier: Int {
        switch self {
        case .dot, .duo, .bar3, .corner: return 0
        case .bar4, .hook, .crook: return 1
        case .tee, .zig, .arch, .plus, .stair: return 2
        }
    }
}

struct Piece: Codable, Equatable {
    var shape: PieceShape
    var rotation = 0

    /// Cases occupées, ramenées à l'origine (0,0) en bas à gauche.
    var cells: [Cell] {
        var pts = shape.base
        for _ in 0..<(rotation % 4) {
            pts = pts.map { ($0.1, -$0.0) }
        }
        let minX = pts.map { $0.0 }.min() ?? 0
        let minY = pts.map { $0.1 }.min() ?? 0
        return pts.map { Cell($0.0 - minX, $0.1 - minY) }
    }

    var width: Int { (cells.map { $0.c }.max() ?? 0) + 1 }
    var height: Int { (cells.map { $0.r }.max() ?? 0) + 1 }

    func rotated() -> Piece {
        Piece(shape: shape, rotation: (rotation + 1) % 4)
    }

    /// Pièce centrée sur la case touchée.
    func placed(at anchor: Cell) -> [Cell] {
        let ox = anchor.c - (width - 1) / 2
        let oy = anchor.r - (height - 1) / 2
        return cells.map { Cell($0.c + ox, $0.r + oy) }
    }

    /// Toutes les positions où l'une des cases de la pièce recouvre la case touchée.
    func alignments(on anchor: Cell) -> [[Cell]] {
        let own = cells
        return own.map { pivot in
            own.map { Cell($0.c - pivot.c + anchor.c, $0.r - pivot.r + anchor.r) }
        }
    }

    static func random(tier: Int, favorSmall: Bool, using rng: inout SeededRNG) -> Piece {
        let pool = PieceShape.allCases.filter { $0.tier <= tier }
        let weights = pool.map { shape -> Int in
            switch shape.tier {
            case 0: return favorSmall ? 5 : 3
            case 1: return 2
            default: return 1
            }
        }
        var pick = rng.int(weights.reduce(0, +))
        var chosen = pool[0]
        for (shape, weight) in zip(pool, weights) {
            if pick < weight {
                chosen = shape
                break
            }
            pick -= weight
        }
        return Piece(shape: chosen, rotation: rng.int(4))
    }
}
