import CoreGraphics
import Foundation

/// Case de la grille. `r` croît vers le haut, comme l'axe y de SpriteKit.
struct Cell: Hashable, Codable {
    var c: Int
    var r: Int

    init(_ c: Int, _ r: Int) {
        self.c = c
        self.r = r
    }

    /// Centre de la case, exprimé en unités de case.
    var center: CGPoint { CGPoint(x: Double(c) + 0.5, y: Double(r) + 0.5) }

    var neighbors4: [Cell] {
        [Cell(c + 1, r), Cell(c - 1, r), Cell(c, r + 1), Cell(c, r - 1)]
    }

    var neighbors8: [Cell] {
        var out: [Cell] = []
        for dc in -1...1 {
            for dr in -1...1 where !(dc == 0 && dr == 0) {
                out.append(Cell(c + dc, r + dr))
            }
        }
        return out
    }

    static func containing(_ p: CGPoint) -> Cell {
        Cell(Int(floor(p.x)), Int(floor(p.y)))
    }
}

enum Board {
    static let cols = 20
    static let rows = 11
    /// Taille d'une case dans le repère du plateau SpriteKit.
    static let cellSize: CGFloat = 40
    /// Dernière colonne constructible : au-delà s'étend le vide puis les îlots ennemis.
    static let maxLandColumn = 12

    /// Emplacements des engins de siège fixes, sur les îlots voisins.
    static let enemySlots: [Cell] = [
        Cell(16, 8), Cell(18, 5), Cell(16, 2), Cell(18, 9),
        Cell(15, 5), Cell(18, 1), Cell(19, 7), Cell(19, 3)
    ]

    static func contains(_ cell: Cell) -> Bool {
        cell.c >= 0 && cell.c < cols && cell.r >= 0 && cell.r < rows
    }
}

/// Générateur déterministe (SplitMix64) : indispensable au défi du jour, identique pour une date donnée.
struct SeededRNG: RandomNumberGenerator, Codable {
    var state: UInt64

    init(seed: UInt64) {
        state = seed &+ 0x9E37_79B9_7F4A_7C15
    }

    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }

    mutating func unit() -> Double {
        Double(next() >> 11) / Double(1 << 53)
    }

    mutating func range(_ r: ClosedRange<Double>) -> Double {
        r.lowerBound + unit() * (r.upperBound - r.lowerBound)
    }

    mutating func int(_ upper: Int) -> Int {
        Int(next() % UInt64(max(upper, 1)))
    }

    mutating func chance(_ p: Double) -> Bool {
        unit() < p
    }
}

extension CGPoint {
    static func + (a: CGPoint, b: CGPoint) -> CGPoint { CGPoint(x: a.x + b.x, y: a.y + b.y) }
    static func - (a: CGPoint, b: CGPoint) -> CGPoint { CGPoint(x: a.x - b.x, y: a.y - b.y) }
    static func * (a: CGPoint, k: CGFloat) -> CGPoint { CGPoint(x: a.x * k, y: a.y * k) }

    var length: CGFloat { sqrt(x * x + y * y) }

    func distance(to other: CGPoint) -> CGFloat { (self - other).length }
}
