import SpriteKit
import UIKit

extension UIColor {
    convenience init(hex: UInt32, alpha: CGFloat = 1) {
        self.init(
            red: CGFloat((hex >> 16) & 0xFF) / 255,
            green: CGFloat((hex >> 8) & 0xFF) / 255,
            blue: CGFloat(hex & 0xFF) / 255,
            alpha: alpha
        )
    }
}

extension UIColor {
    func blended(with other: UIColor, _ amount: CGFloat) -> UIColor {
        var r1: CGFloat = 0, g1: CGFloat = 0, b1: CGFloat = 0, a1: CGFloat = 0
        var r2: CGFloat = 0, g2: CGFloat = 0, b2: CGFloat = 0, a2: CGFloat = 0
        getRed(&r1, green: &g1, blue: &b1, alpha: &a1)
        other.getRed(&r2, green: &g2, blue: &b2, alpha: &a2)
        return UIColor(red: r1 + (r2 - r1) * amount, green: g1 + (g2 - g1) * amount,
                       blue: b1 + (b2 - b1) * amount, alpha: 1)
    }
}

/// Tous les visuels du plateau sont dessinés ici en vectoriel puis mis en cache comme textures :
/// le jeu n'embarque aucune image externe.
enum Art {
    private static var cache: [String: SKTexture] = [:]

    static func texture(_ key: String, size: CGSize, draw: (CGContext, CGRect) -> Void) -> SKTexture {
        if let cached = cache[key] { return cached }
        let format = UIGraphicsImageRendererFormat()
        format.scale = 3
        format.opaque = false
        let image = UIGraphicsImageRenderer(size: size, format: format).image { renderer in
            draw(renderer.cgContext, CGRect(origin: .zero, size: size))
        }
        let texture = SKTexture(image: image)
        cache[key] = texture
        return texture
    }

    private static func fill(_ ctx: CGContext, _ path: UIBezierPath, _ colors: [UInt32], from: CGPoint, to: CGPoint) {
        ctx.saveGState()
        path.addClip()
        let cgColors = colors.map { UIColor(hex: $0).cgColor } as CFArray
        if let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: cgColors, locations: nil) {
            ctx.drawLinearGradient(gradient, start: from, end: to,
                                   options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
        }
        ctx.restoreGState()
    }

    private static func stroke(_ path: UIBezierPath, _ hex: UInt32, _ width: CGFloat, alpha: CGFloat = 1) {
        UIColor(hex: hex, alpha: alpha).setStroke()
        path.lineWidth = width
        path.lineCapStyle = .round
        path.lineJoinStyle = .round
        path.stroke()
    }

    private static func polyline(_ points: [(CGFloat, CGFloat)], closed: Bool = false) -> UIBezierPath {
        let path = UIBezierPath()
        for (i, p) in points.enumerated() {
            let point = CGPoint(x: p.0, y: p.1)
            if i == 0 { path.move(to: point) } else { path.addLine(to: point) }
        }
        if closed { path.close() }
        return path
    }

    // MARK: Formes génériques

    static let glow = texture("glow", size: CGSize(width: 64, height: 64)) { ctx, rect in
        let colors = [UIColor.white.cgColor, UIColor.white.withAlphaComponent(0).cgColor] as CFArray
        if let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors, locations: [0, 1]) {
            let center = CGPoint(x: rect.midX, y: rect.midY)
            ctx.drawRadialGradient(gradient, startCenter: center, startRadius: 0, endCenter: center, endRadius: 32, options: [])
        }
    }

    static let ring = texture("ring", size: CGSize(width: 64, height: 64)) { _, rect in
        stroke(UIBezierPath(ovalIn: rect.insetBy(dx: 4, dy: 4)), 0xFFFFFF, 4)
    }

    static let tile = texture("tile", size: CGSize(width: 40, height: 40)) { _, rect in
        UIColor.white.setFill()
        UIBezierPath(roundedRect: rect.insetBy(dx: 2, dy: 2), cornerRadius: 7).fill()
    }

    static let disc = texture("disc", size: CGSize(width: 64, height: 64)) { _, rect in
        UIColor.white.setFill()
        UIBezierPath(ovalIn: rect.insetBy(dx: 1, dy: 1)).fill()
    }

    static let streak = texture("streak", size: CGSize(width: 4, height: 24)) { _, rect in
        UIColor.white.setFill()
        UIBezierPath(roundedRect: rect, cornerRadius: 2).fill()
    }

    static let petal = texture("petal", size: CGSize(width: 12, height: 8)) { _, rect in
        UIColor.white.setFill()
        UIBezierPath(ovalIn: rect).fill()
    }

    static func sky(_ theme: SkyTheme) -> SKTexture {
        texture("sky-\(theme.name)", size: CGSize(width: 8, height: 256)) { ctx, rect in
            fill(ctx, UIBezierPath(rect: rect), [theme.top, theme.mid, theme.bottom],
                 from: CGPoint(x: 0, y: 0), to: CGPoint(x: 0, y: rect.maxY))
        }
    }

    static let cloud = texture("cloud", size: CGSize(width: 220, height: 90)) { _, _ in
        UIColor.white.withAlphaComponent(0.9).setFill()
        let blobs: [(CGFloat, CGFloat, CGFloat)] = [(50, 58, 30), (88, 44, 38), (130, 50, 34), (168, 60, 26), (110, 64, 30)]
        for blob in blobs {
            UIBezierPath(ovalIn: CGRect(x: blob.0 - blob.2, y: blob.1 - blob.2, width: blob.2 * 2, height: blob.2 * 2)).fill()
        }
    }

    static let farIsland = texture("farIsland", size: CGSize(width: 240, height: 170)) { _, _ in
        UIColor.white.setFill()
        UIBezierPath(ovalIn: CGRect(x: 10, y: 36, width: 220, height: 44)).fill()
        polyline([(20, 60), (220, 60), (176, 104), (150, 96), (124, 162), (96, 110), (70, 122), (48, 88)], closed: true).fill()
        // Silhouette d'une citadelle lointaine.
        UIBezierPath(rect: CGRect(x: 96, y: 12, width: 20, height: 34)).fill()
        UIBezierPath(rect: CGRect(x: 124, y: 22, width: 30, height: 24)).fill()
        polyline([(92, 12), (106, 0), (120, 12)], closed: true).fill()
    }

    // MARK: Île du joueur

    static let islandMargin: CGFloat = 10
    static let islandDepth: CGFloat = 80

    static func islandCanvas(columns: Int) -> CGSize {
        CGSize(width: CGFloat(columns) * Board.cellSize + islandMargin * 2,
               height: CGFloat(Board.rows) * Board.cellSize + islandMargin + islandDepth)
    }

    /// L'île entière est peinte en une seule texture : l'union des cases se remplit ainsi sans
    /// couture, ce que des formes SpriteKit superposées ne garantissent pas.
    /// `origin` : première colonne de l'île. `shade` : assombrit le sol (île ennemie).
    static func island(land: Set<Cell>, theme: SkyTheme, seed: UInt64, origin: Int = 0,
                       columns: Int = Board.maxLandColumn + 1, shade: CGFloat = 0) -> SKTexture {
        let canvas = islandCanvas(columns: columns)
        return texture("island-\(theme.key)-\(seed)-\(land.count)-\(origin)-\(shade)", size: canvas) { ctx, _ in
            let cs = Board.cellSize
            var rng = SeededRNG(seed: seed &+ 99)
            let top = UIBezierPath(), rim = UIBezierPath(), cliff = UIBezierPath(), rocks = UIBezierPath()
            let cells = land.sorted(by: { ($0.c, $0.r) < ($1.c, $1.r) })
            for cell in cells {
                // Le contexte UIKit a l'axe y vers le bas : la rangée 0 est en bas de l'image.
                let x = islandMargin + CGFloat(cell.c - origin) * cs
                let y = islandMargin + CGFloat(Board.rows - 1 - cell.r) * cs
                let rect = CGRect(x: x - 3, y: y - 3, width: cs + 6, height: cs + 6)
                top.append(UIBezierPath(roundedRect: rect, cornerRadius: 11))
                rim.append(UIBezierPath(roundedRect: rect.offsetBy(dx: 0, dy: 5), cornerRadius: 11))
                cliff.append(UIBezierPath(roundedRect: rect.offsetBy(dx: 0, dy: 18), cornerRadius: 11))
                if !land.contains(Cell(cell.c, cell.r - 1)) {
                    let base = y + cs + 18
                    let depth = CGFloat(rng.range(14...46))
                    rocks.append(polyline([(x + 2, base), (x + cs - 2, base),
                                           (x + cs / 2 + CGFloat(rng.range(-8...8)), base + depth)], closed: true))
                }
            }
            let dusk = UIColor(hex: 0x2A1626)
            let grass = UIColor(hex: theme.island).blended(with: dusk, shade)
            let stone = UIColor(hex: theme.cliff).blended(with: dusk, shade)
            stone.blended(with: .black, 0.35).setFill()
            rocks.fill()
            stone.setFill()
            cliff.fill()
            grass.blended(with: .black, 0.3).setFill()
            rim.fill()
            grass.setFill()
            top.fill()
            ctx.saveGState()
            top.addClip()
            groundDetails(theme.ground, cells: cells, origin: origin, base: grass, rng: &rng)
            let sheen = [UIColor.white.withAlphaComponent(0.16).cgColor, UIColor.white.withAlphaComponent(0).cgColor] as CFArray
            if let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: sheen, locations: nil) {
                ctx.drawLinearGradient(gradient, start: .zero, end: CGPoint(x: 0, y: canvas.height * 0.7), options: [])
            }
            ctx.restoreGState()
        }
    }

    /// Détails du sol propres à chaque décor : touffes d'herbe, dunes, congères, cailloux, lave.
    private static func groundDetails(_ ground: Ground, cells: [Cell], origin: Int, base: UIColor, rng: inout SeededRNG) {
        let cs = Board.cellSize
        for cell in cells {
            let x = islandMargin + CGFloat(cell.c - origin) * cs
            let y = islandMargin + CGFloat(Board.rows - 1 - cell.r) * cs
            let px = x + CGFloat(rng.range(6...34)), py = y + CGFloat(rng.range(6...34))
            let roll = rng.unit()
            switch ground {
            case .grass:
                guard roll < 0.55 else { continue }
                base.blended(with: roll < 0.3 ? .black : .white, 0.14).setFill()
                UIBezierPath(ovalIn: CGRect(x: px - 7, y: py - 4, width: 14, height: 8)).fill()
            case .sand:
                guard roll < 0.6 else { continue }
                let dune = UIBezierPath()
                dune.move(to: CGPoint(x: px - 12, y: py))
                dune.addQuadCurve(to: CGPoint(x: px + 12, y: py), controlPoint: CGPoint(x: px, y: py - 7))
                base.blended(with: .white, 0.3).setStroke()
                dune.lineWidth = 2
                dune.lineCapStyle = .round
                dune.stroke()
            case .snow:
                guard roll < 0.7 else { continue }
                UIColor.white.withAlphaComponent(0.55).setFill()
                UIBezierPath(ovalIn: CGRect(x: px - 11, y: py - 6, width: 22, height: 12)).fill()
            case .rock:
                guard roll < 0.6 else { continue }
                base.blended(with: .black, 0.3).setFill()
                UIBezierPath(ovalIn: CGRect(x: px - 4, y: py - 3, width: 8, height: 6)).fill()
                base.blended(with: .white, 0.2).setFill()
                UIBezierPath(ovalIn: CGRect(x: px + 5, y: py + 2, width: 5, height: 4)).fill()
            case .lava:
                guard roll < 0.5 else { continue }
                let crack = polyline([(px - 10, py - 4), (px - 2, py + 2), (px + 4, py - 3), (px + 11, py + 5)])
                stroke(crack, 0xFF7A2E, 3.2, alpha: 0.35)
                stroke(crack, 0xFFD23F, 1.2, alpha: 0.9)
            }
        }
    }

    // MARK: Forteresse du joueur

    /// `damage` : 0 intact, 1 fissuré, 2 près de céder. `tier` : niveau de renfort visible.
    /// `style` : pierre du château du joueur pour ce niveau.
    static func wall(damage: Int, tier: Int, style: Int = 0) -> SKTexture {
        let look = CastleStyle.player[style % CastleStyle.player.count]
        var stone = [look.light, look.dark]
        if tier >= 2 {
            stone = [0xF4E3B0, 0xB58F3F]
        } else if tier == 1 {
            stone = [0xFFFFFF, look.dark]
        }
        return block("wall-\(damage)-\(tier)-\(style % CastleStyle.player.count)", stone: stone,
                     joint: look.trim, edge: tier >= 1 ? 0xF5B94A : look.trim, edgeWidth: tier >= 1 ? 2.2 : 1.5,
                     damage: damage, spikes: nil)
    }

    /// Texture d'un mur : la case elle-même, plus la face avant qui dépasse en dessous.
    static let wallCanvas = CGSize(width: 40, height: 48)
    /// Point d'ancrage qui place le dessus du mur exactement sur sa case.
    static let wallAnchor = CGPoint(x: 0.5, y: 28.0 / 48.0)

    /// Mur du château ennemi : même taille, pierre du style ennemi et créneaux à sa couleur.
    static func enemyWall(damage: Int, style: CastleStyle) -> SKTexture {
        block("ewall-\(damage)-\(style.name)", stone: [style.light, style.dark], joint: style.trim,
              edge: style.trim, edgeWidth: 2, damage: damage, spikes: style.banner)
    }

    private static func block(_ key: String, stone: [UInt32], joint: UInt32, edge: UInt32, edgeWidth: CGFloat,
                              damage: Int, spikes: UInt32?) -> SKTexture {
        texture(key, size: wallCanvas) { ctx, _ in
            // Le mur a de l'épaisseur : sa face avant dépasse sous la case, plus sombre que le dessus.
            let rect = CGRect(x: 0, y: 0, width: 40, height: 40)
            let radius: CGFloat = spikes == nil ? 7 : 4
            let front = UIBezierPath(roundedRect: CGRect(x: 1.5, y: 10, width: 37, height: 36.5), cornerRadius: radius)
            UIColor(hex: stone.last ?? 0x6F7B96).blended(with: .black, 0.38).setFill()
            front.fill()
            stroke(front, edge, edgeWidth, alpha: 0.9)
            let body = UIBezierPath(roundedRect: rect.insetBy(dx: 1.5, dy: 1.5), cornerRadius: radius)
            fill(ctx, body, stone, from: CGPoint(x: 0, y: 0), to: CGPoint(x: 0, y: 40))

            ctx.saveGState()
            body.addClip()
            stroke(polyline([(2, 20), (38, 20)]), joint, 1.5, alpha: 0.45)
            stroke(polyline([(14, 2), (14, 20)]), joint, 1.5, alpha: 0.45)
            stroke(polyline([(26, 20), (26, 38)]), joint, 1.5, alpha: 0.45)
            stroke(polyline([(4, 4.5), (36, 4.5)]), 0xFFFFFF, 2, alpha: 0.55)
            if let spikes {
                // Quatre merlons colorés : un mur ennemi se reconnaît même sans la couleur de la pierre.
                UIColor(hex: spikes).setFill()
                for corner in [CGPoint(x: 5, y: 5), CGPoint(x: 27, y: 5), CGPoint(x: 5, y: 27), CGPoint(x: 27, y: 27)] {
                    UIBezierPath(roundedRect: CGRect(x: corner.x, y: corner.y, width: 8, height: 8), cornerRadius: 2).fill()
                }
            }
            if damage >= 1 {
                stroke(polyline([(8, 5), (15, 15), (11, 24), (19, 35)]), 0x1B2145, 2.2, alpha: 0.85)
            }
            if damage >= 2 {
                stroke(polyline([(31, 4), (24, 14), (31, 22), (26, 36)]), 0x1B2145, 2.2, alpha: 0.85)
                stroke(polyline([(15, 15), (24, 14)]), 0x1B2145, 1.8, alpha: 0.8)
                UIColor(hex: 0x1B2145, alpha: 0.28).setFill()
                UIBezierPath(rect: rect).fill()
                UIColor(hex: 0xFF6B5E, alpha: 0.22).setFill()
                UIBezierPath(rect: rect).fill()
            }
            ctx.restoreGState()

            stroke(body, edge, edgeWidth)
        }
    }

    /// Donjon ennemi vu de dessus. Quatre silhouettes selon le style du château.
    static func keep(_ style: CastleStyle) -> SKTexture {
        texture("keep-\(style.name)", size: CGSize(width: 72, height: 72)) { ctx, rect in
            let center = CGPoint(x: 36, y: 36)
            func ngon(_ sides: Int, _ radius: CGFloat, turn: CGFloat = 0, inner: CGFloat? = nil) -> UIBezierPath {
                var points: [(CGFloat, CGFloat)] = []
                let count = inner == nil ? sides : sides * 2
                for i in 0..<count {
                    let angle = turn + 2 * .pi * CGFloat(i) / CGFloat(count)
                    let r = (inner != nil && i % 2 == 1) ? inner! : radius
                    points.append((center.x + cos(angle) * r, center.y + sin(angle) * r))
                }
                return polyline(points, closed: true)
            }
            let outline: UIBezierPath
            switch style.keep {
            case 1: outline = UIBezierPath(roundedRect: rect.insetBy(dx: 9, dy: 9), cornerRadius: 6)
            case 2: outline = ngon(6, 31, turn: .pi / 6)
            case 3: outline = ngon(8, 33, turn: .pi / 8, inner: 23)
            default: outline = UIBezierPath(ovalIn: rect.insetBy(dx: 6, dy: 6))
            }
            fill(ctx, outline, [style.light, style.dark], from: CGPoint(x: 0, y: 4), to: CGPoint(x: 0, y: 68))
            stroke(outline, style.trim, 2.5)
            if style.keep == 1 {
                for corner in [CGPoint(x: 12, y: 12), CGPoint(x: 60, y: 12), CGPoint(x: 12, y: 60), CGPoint(x: 60, y: 60)] {
                    let turret = UIBezierPath(ovalIn: CGRect(x: corner.x - 9, y: corner.y - 9, width: 18, height: 18))
                    fill(ctx, turret, [style.light, style.dark], from: CGPoint(x: 0, y: corner.y - 9), to: CGPoint(x: 0, y: corner.y + 9))
                    stroke(turret, style.trim, 2)
                }
            }
            // Chemin de ronde, toit et bannière.
            stroke(UIBezierPath(ovalIn: rect.insetBy(dx: 17, dy: 17)), style.trim, 2, alpha: 0.6)
            let roof = UIBezierPath(ovalIn: rect.insetBy(dx: 23, dy: 23))
            fill(ctx, roof, [style.banner, style.trim], from: CGPoint(x: 0, y: 23), to: CGPoint(x: 0, y: 58))
            stroke(roof, style.trim, 1.5)
            stroke(polyline([(36, 36), (36, 18)]), 0xFFFFFF, 2)
            UIColor(hex: style.banner).setFill()
            let flag = polyline([(36, 18), (52, 23), (36, 28)], closed: true)
            flag.fill()
            stroke(flag, style.trim, 1.2)
        }
    }

    static let crystal = texture("crystal", size: CGSize(width: 48, height: 64)) { ctx, _ in
        let shape = polyline([(24, 2), (44, 24), (24, 62), (4, 24)], closed: true)
        fill(ctx, shape, [0xB6FFF6, 0x2ED3C6, 0x8B5CF6], from: CGPoint(x: 10, y: 0), to: CGPoint(x: 38, y: 64))
        UIColor.white.withAlphaComponent(0.4).setFill()
        polyline([(24, 2), (24, 24), (4, 24)], closed: true).fill()
        UIColor(hex: 0x3B1E8F, alpha: 0.28).setFill()
        polyline([(24, 24), (44, 24), (24, 62)], closed: true).fill()
        stroke(polyline([(4, 24), (44, 24)]), 0xFFFFFF, 1.2, alpha: 0.7)
        stroke(polyline([(24, 2), (24, 62)]), 0xFFFFFF, 1.2, alpha: 0.5)
        stroke(shape, 0xFFFFFF, 2, alpha: 0.9)
    }

    static let cannonBase = texture("cannonBase", size: CGSize(width: 40, height: 40)) { ctx, rect in
        let disc = UIBezierPath(ovalIn: rect.insetBy(dx: 4, dy: 4))
        fill(ctx, disc, [0x46528A, 0x161B3D], from: CGPoint(x: 0, y: 4), to: CGPoint(x: 0, y: 36))
        stroke(disc, 0xF5B94A, 2.5)
        UIColor(hex: 0x2ED3C6).setFill()
        UIBezierPath(ovalIn: rect.insetBy(dx: 15, dy: 15)).fill()
    }

    static let cannonBarrel = texture("cannonBarrel", size: CGSize(width: 40, height: 14)) { ctx, _ in
        let barrel = UIBezierPath(roundedRect: CGRect(x: 1, y: 2, width: 38, height: 10), cornerRadius: 4)
        fill(ctx, barrel, [0xEEF3FF, 0x7C8AA8], from: CGPoint(x: 0, y: 2), to: CGPoint(x: 0, y: 12))
        UIColor(hex: 0xF5B94A).setFill()
        UIBezierPath(roundedRect: CGRect(x: 30, y: 1, width: 6, height: 12), cornerRadius: 2).fill()
        stroke(barrel, 0x161B3D, 1.5)
    }

    // MARK: Ennemis (dessinés vus de dessus)

    static func enemy(_ kind: EnemyKind, armored: Bool) -> SKTexture {
        switch kind {
        case .catapult: return catapult(armored)
        case .ballista: return ballista(armored)
        case .ram: return ram(armored)
        case .airship: return airship(armored)
        case .sapper: return sapper
        case .colossus: return colossus
        }
    }

    /// Repère de forme ajouté aux ennemis quand l'option « repères visuels » est active :
    /// l'ennemi ne se reconnaît alors plus seulement à sa couleur.
    static let cue = texture("cue", size: CGSize(width: 16, height: 14)) { _, _ in
        let triangle = polyline([(8, 13), (1, 1), (15, 1)], closed: true)
        UIColor.white.setFill()
        triangle.fill()
        stroke(triangle, 0x0B1030, 1.5)
    }

    private static let sapper = texture("sapper", size: CGSize(width: 36, height: 36)) { ctx, _ in
        let body = UIBezierPath(ovalIn: CGRect(x: 5, y: 7, width: 24, height: 24))
        fill(ctx, body, [0x5A4A66, 0x1E1830], from: CGPoint(x: 0, y: 7), to: CGPoint(x: 0, y: 31))
        ctx.saveGState()
        body.addClip()
        UIColor(hex: 0xFF6B5E).setFill()
        UIBezierPath(rect: CGRect(x: 5, y: 16, width: 24, height: 6)).fill()
        ctx.restoreGState()
        stroke(body, 0x0B1030, 1.5)
        stroke(polyline([(24, 9), (29, 4)]), 0xE0B07A, 2)
        UIColor(hex: 0xFFD772).setFill()
        UIBezierPath(ovalIn: CGRect(x: 27, y: 1, width: 7, height: 7)).fill()
    }

    private static let colossus = texture("colossus", size: CGSize(width: 88, height: 88)) { ctx, _ in
        let hull = polyline([(26, 4), (62, 4), (84, 26), (84, 62), (62, 84), (26, 84), (4, 62), (4, 26)], closed: true)
        fill(ctx, hull, [0x6A6480, 0x24213A], from: CGPoint(x: 0, y: 4), to: CGPoint(x: 0, y: 84))
        stroke(hull, 0x0B1030, 2.5)
        stroke(UIBezierPath(ovalIn: CGRect(x: 20, y: 20, width: 48, height: 48)), 0xF5B94A, 3)
        UIColor(hex: 0x0B1030).setFill()
        UIBezierPath(ovalIn: CGRect(x: 32, y: 32, width: 24, height: 24)).fill()
        UIColor(hex: 0xFF6B5E).setFill()
        UIBezierPath(ovalIn: CGRect(x: 38, y: 38, width: 12, height: 12)).fill()
        for turret in [CGPoint(x: 22, y: 22), CGPoint(x: 66, y: 22), CGPoint(x: 22, y: 66), CGPoint(x: 66, y: 66)] {
            let disc = UIBezierPath(ovalIn: CGRect(x: turret.x - 7, y: turret.y - 7, width: 14, height: 14))
            UIColor(hex: 0xFF6B5E).setFill()
            disc.fill()
            stroke(disc, 0x0B1030, 1.5)
        }
        UIColor(hex: 0xFF6B5E).setFill()
        polyline([(4, 40), (-0, 44), (4, 48)], closed: true).fill()
    }

    private static func plating(_ rect: CGRect) {
        let plate = UIBezierPath(roundedRect: rect, cornerRadius: 5)
        stroke(plate, 0xDDE4F2, 3)
        stroke(plate, 0x4A5470, 1)
        UIColor(hex: 0x4A5470).setFill()
        for corner in [CGPoint(x: rect.minX + 4, y: rect.minY + 4), CGPoint(x: rect.maxX - 4, y: rect.minY + 4),
                       CGPoint(x: rect.minX + 4, y: rect.maxY - 4), CGPoint(x: rect.maxX - 4, y: rect.maxY - 4)] {
            UIBezierPath(ovalIn: CGRect(x: corner.x - 1.5, y: corner.y - 1.5, width: 3, height: 3)).fill()
        }
    }

    private static func catapult(_ armored: Bool) -> SKTexture {
        texture("catapult-\(armored)", size: CGSize(width: 44, height: 44)) { ctx, _ in
            UIColor(hex: 0x2B1D14).setFill()
            for wheel in [CGRect(x: 10, y: 5, width: 8, height: 5), CGRect(x: 28, y: 5, width: 8, height: 5),
                          CGRect(x: 10, y: 34, width: 8, height: 5), CGRect(x: 28, y: 34, width: 8, height: 5)] {
                UIBezierPath(roundedRect: wheel, cornerRadius: 2).fill()
            }
            let frame = UIBezierPath(roundedRect: CGRect(x: 10, y: 9, width: 28, height: 26), cornerRadius: 5)
            fill(ctx, frame, [0xC48A52, 0x7A4E2A], from: CGPoint(x: 0, y: 9), to: CGPoint(x: 0, y: 35))
            stroke(frame, 0x3A2415, 1.5)
            stroke(polyline([(32, 22), (9, 22)]), 0x3A2415, 5)
            stroke(polyline([(32, 22), (9, 22)]), 0xE0B07A, 2)
            let bucket = UIBezierPath(ovalIn: CGRect(x: 2, y: 15, width: 14, height: 14))
            fill(ctx, bucket, [0xFF9A8F, 0xD9433A], from: CGPoint(x: 0, y: 15), to: CGPoint(x: 0, y: 29))
            stroke(bucket, 0x5A1712, 1.5)
            UIColor(hex: 0xFF6B5E).setFill()
            polyline([(34, 12), (42, 16), (34, 20)], closed: true).fill()
            if armored { plating(CGRect(x: 12, y: 11, width: 24, height: 22)) }
        }
    }

    private static func ballista(_ armored: Bool) -> SKTexture {
        texture("ballista-\(armored)", size: CGSize(width: 44, height: 44)) { ctx, _ in
            let stock = UIBezierPath(roundedRect: CGRect(x: 12, y: 18, width: 28, height: 8), cornerRadius: 3)
            fill(ctx, stock, [0xC48A52, 0x7A4E2A], from: CGPoint(x: 0, y: 18), to: CGPoint(x: 0, y: 26))
            stroke(stock, 0x3A2415, 1.5)
            let bow = UIBezierPath()
            bow.move(to: CGPoint(x: 26, y: 4))
            bow.addQuadCurve(to: CGPoint(x: 26, y: 40), controlPoint: CGPoint(x: 4, y: 22))
            stroke(bow, 0x3A2415, 5.5)
            stroke(bow, 0xFF6B5E, 3)
            stroke(polyline([(26, 4), (34, 22), (26, 40)]), 0xF5E6C8, 1.2)
            stroke(polyline([(34, 22), (4, 22)]), 0xDCE4F5, 2.2)
            UIColor(hex: 0xFF6B5E).setFill()
            polyline([(1, 22), (9, 17.5), (9, 26.5)], closed: true).fill()
            if armored { plating(CGRect(x: 20, y: 14, width: 20, height: 16)) }
        }
    }

    private static func ram(_ armored: Bool) -> SKTexture {
        texture("ram-\(armored)", size: CGSize(width: 48, height: 28)) { ctx, _ in
            let log = UIBezierPath(roundedRect: CGRect(x: 30, y: 10, width: 12, height: 8), cornerRadius: 2)
            fill(ctx, log, [0xEEF3FF, 0x7C8AA8], from: CGPoint(x: 0, y: 10), to: CGPoint(x: 0, y: 18))
            UIColor(hex: 0x7C8AA8).setFill()
            polyline([(41, 8), (47, 14), (41, 20)], closed: true).fill()
            stroke(polyline([(41, 8), (47, 14), (41, 20)], closed: true), 0x2A3150, 1.2)
            let roof = UIBezierPath(roundedRect: CGRect(x: 3, y: 3, width: 30, height: 22), cornerRadius: 6)
            fill(ctx, roof, [0xC48A52, 0x6B4124], from: CGPoint(x: 0, y: 3), to: CGPoint(x: 0, y: 25))
            stroke(polyline([(12, 4), (12, 24)]), 0x3A2415, 1.2, alpha: 0.6)
            stroke(polyline([(22, 4), (22, 24)]), 0x3A2415, 1.2, alpha: 0.6)
            UIColor(hex: 0xFF6B5E).setFill()
            UIBezierPath(rect: CGRect(x: 15, y: 3, width: 4, height: 22)).fill()
            stroke(roof, 0x3A2415, 1.5)
            if armored { plating(CGRect(x: 5, y: 5, width: 26, height: 18)) }
        }
    }

    private static func airship(_ armored: Bool) -> SKTexture {
        texture("airship-\(armored)", size: CGSize(width: 64, height: 40)) { ctx, _ in
            UIColor(hex: 0x6D3FD1).setFill()
            polyline([(50, 20), (63, 8), (63, 32)], closed: true).fill()
            let balloon = UIBezierPath(ovalIn: CGRect(x: 2, y: 4, width: 54, height: 32))
            fill(ctx, balloon, [0xC4B0FF, 0x6D3FD1], from: CGPoint(x: 0, y: 4), to: CGPoint(x: 0, y: 36))
            ctx.saveGState()
            balloon.addClip()
            UIColor(hex: 0xFF6B5E, alpha: 0.9).setFill()
            for x in [14.0, 27.0, 40.0] {
                UIBezierPath(rect: CGRect(x: x, y: 0, width: 5, height: 40)).fill()
            }
            UIColor.white.withAlphaComponent(0.28).setFill()
            UIBezierPath(ovalIn: CGRect(x: 8, y: 6, width: 36, height: 10)).fill()
            ctx.restoreGState()
            stroke(balloon, 0x2B1466, 1.5)
            if armored {
                stroke(UIBezierPath(ovalIn: CGRect(x: 5, y: 7, width: 48, height: 26)), 0xDDE4F2, 2.5)
            }
        }
    }
}
