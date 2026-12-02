import SpriteKit
import UIKit

/// Les deux peuples de petites créatures : les Bricolos (l'équipe du joueur) et les Ronchons
/// (l'équipage des engins ennemis). Ce ne sont que des acteurs de mise en scène : ils ne
/// changent rien aux règles et ne reçoivent jamais de toucher.
enum Faction {
    case bricolo, ronchon
}

enum CreaturePose: CaseIterable {
    case stand, cheer, panic, dizzy, sooty, cry, sleep, parachute, flag, earsCovered
}

/// Plafond du nombre de créatures présentes en même temps, pour rester fluide.
enum CreatureCensus {
    static fileprivate(set) var alive = 0

    static func canSpawn(reduceEffects: Bool) -> Bool {
        alive < (reduceEffects ? 20 : 40)
    }
}

// MARK: - Dessin

/// Les créatures sont dessinées dans un repère de 28 × 32 unités (celui de la planche validée),
/// placé dans une toile de 36 × 44 pour laisser la place au parachute, au drapeau et aux chapeaux
/// qui s'envolent.
private enum Sketch {
    static let canvas = CGSize(width: 36, height: 44)
    static let origin = CGPoint(x: 4, y: 10)
    static let ink: UInt32 = 0x0B1030

    enum Arms { case down, up, flail, ears, flag }
    enum Eyes { case normal, happy, wide, closed, dizzy, squeeze }
    enum Mouth { case smile, frown, grin, teeth, oh, flat, wobble, small }

    struct Look {
        var arms = Arms.down
        var eyes = Eyes.normal
        var mouth = Mouth.smile
        /// Décalage et rotation (en degrés) du casque ou de la casserole ; `nil` : envolé.
        var hat: (dx: CGFloat, dy: CGFloat, angle: CGFloat)? = (0, 0, 0)
        var sweat = false
        var stars = false
        var soot = false
        var tears = false
        var parachute = false
        var flag = false
    }

    static func look(_ faction: Faction, _ pose: CreaturePose) -> Look {
        let bri = faction == .bricolo
        var l = Look()
        l.mouth = bri ? .smile : .frown
        if !bri { l.hat = (0, 0, 8) }
        switch pose {
        case .stand:
            break
        case .cheer:
            l.arms = .up
            l.eyes = .happy
            l.mouth = bri ? .grin : .teeth
            l.hat = bri ? (0, -1.5, 0) : (0, -1, -6)
        case .panic:
            l.arms = .flail
            l.eyes = .wide
            l.mouth = .oh
            l.hat = bri ? (0, -5, -18) : (-2, -6, -25)
            l.sweat = bri
        case .dizzy:
            l.eyes = .dizzy
            l.mouth = .wobble
            l.hat = (1, 1, 20)
            l.stars = true
        case .sooty:
            l.eyes = .wide
            l.mouth = .flat
            l.hat = nil
            l.soot = true
        case .cry:
            l.eyes = .squeeze
            l.mouth = .wobble
            l.tears = true
        case .sleep:
            l.eyes = .closed
            l.mouth = .small
            l.hat = (0, 2, -8)
        case .parachute:
            l.arms = .up
            l.eyes = .wide
            l.mouth = .oh
            l.parachute = true
        case .flag:
            l.arms = .flag
            l.flag = true
        case .earsCovered:
            l.arms = .ears
            l.eyes = .squeeze
            l.mouth = .flat
        }
        return l
    }

    // MARK: Outils

    static func color(_ hex: UInt32, _ alpha: CGFloat = 1) -> UIColor { UIColor(hex: hex, alpha: alpha) }

    static func gradient(_ ctx: CGContext, _ path: UIBezierPath, _ top: UInt32, _ bottom: UInt32, _ y0: CGFloat, _ y1: CGFloat) {
        ctx.saveGState()
        path.addClip()
        let colors = [color(top).cgColor, color(bottom).cgColor] as CFArray
        if let g = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors, locations: nil) {
            ctx.drawLinearGradient(g, start: CGPoint(x: 0, y: y0), end: CGPoint(x: 0, y: y1),
                                   options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
        }
        ctx.restoreGState()
    }

    static func stroke(_ path: UIBezierPath, _ hex: UInt32 = ink, _ width: CGFloat, alpha: CGFloat = 1) {
        color(hex, alpha).setStroke()
        path.lineWidth = width
        path.lineCapStyle = .round
        path.lineJoinStyle = .round
        path.stroke()
    }

    static func fill(_ path: UIBezierPath, _ hex: UInt32, alpha: CGFloat = 1) {
        color(hex, alpha).setFill()
        path.fill()
    }

    static func oval(_ cx: CGFloat, _ cy: CGFloat, _ rx: CGFloat, _ ry: CGFloat) -> UIBezierPath {
        UIBezierPath(ovalIn: CGRect(x: cx - rx, y: cy - ry, width: rx * 2, height: ry * 2))
    }

    static func line(_ a: (CGFloat, CGFloat), _ b: (CGFloat, CGFloat)) -> UIBezierPath {
        let p = UIBezierPath()
        p.move(to: CGPoint(x: a.0, y: a.1))
        p.addLine(to: CGPoint(x: b.0, y: b.1))
        return p
    }

    static func curve(_ a: (CGFloat, CGFloat), _ c: (CGFloat, CGFloat), _ b: (CGFloat, CGFloat)) -> UIBezierPath {
        let p = UIBezierPath()
        p.move(to: CGPoint(x: a.0, y: a.1))
        p.addQuadCurve(to: CGPoint(x: b.0, y: b.1), controlPoint: CGPoint(x: c.0, y: c.1))
        return p
    }

    static func star(_ cx: CGFloat, _ cy: CGFloat, _ r: CGFloat) -> UIBezierPath {
        let p = UIBezierPath()
        for i in 0..<10 {
            let radius = i % 2 == 0 ? r : r * 0.45
            let a = -CGFloat.pi / 2 + CGFloat(i) * .pi / 5
            let point = CGPoint(x: cx + cos(a) * radius, y: cy + sin(a) * radius)
            if i == 0 { p.move(to: point) } else { p.addLine(to: point) }
        }
        p.close()
        return p
    }

    // MARK: Créature complète

    static func draw(_ ctx: CGContext, _ faction: Faction, _ pose: CreaturePose) {
        let l = look(faction, pose)
        ctx.translateBy(x: origin.x, y: origin.y)
        if l.parachute { drawParachute(faction) }
        if faction == .bricolo { drawBricolo(ctx, l) } else { drawRonchon(ctx, l) }
        if l.flag { drawFlag() }
        if l.stars {
            for (x, y) in [(6.0, 7.0), (14.0, 4.0), (22.0, 7.0)] as [(CGFloat, CGFloat)] {
                let s = star(x, y, 2.4)
                fill(s, 0xFFD772)
                stroke(s, ink, 0.6)
            }
        }
    }

    static func drawArms(_ arms: Arms, color armColor: UInt32, width: CGFloat, left: CGFloat, right: CGFloat, y: CGFloat) {
        let ends: [((CGFloat, CGFloat), (CGFloat, CGFloat))]
        switch arms {
        case .down: ends = [((left, y), (left - 3, y + 3.8)), ((right, y), (right + 3, y + 3.8))]
        case .up: ends = [((left + 0.5, y - 2), (left - 2.5, y - 9.5)), ((right - 0.5, y - 2), (right + 2.5, y - 9.5))]
        case .flail: ends = [((left + 0.5, y - 1.5), (left - 3.5, y - 7)), ((right - 0.5, y - 1.5), (right + 3.5, y - 5))]
        case .ears: ends = [((left + 0.5, y - 1), (left - 0.5, y - 7.5)), ((right - 0.5, y - 1), (right + 0.5, y - 7.5))]
        case .flag: ends = [((left, y), (left - 3, y + 3.8)), ((right - 0.5, y - 2), (right + 2, y - 9))]
        }
        for (a, b) in ends { stroke(line(a, b), armColor, width) }
        if arms == .ears {
            for x in [left - 0.5, right + 0.5] {
                let hand = oval(x, y - 8, 2, 2)
                fill(hand, armColor)
                stroke(hand, ink, 0.9)
            }
        }
    }

    static func drawEyes(_ eyes: Eyes, centers: [CGFloat], y: CGFloat, r: CGFloat, pupil: CGFloat) {
        for cx in centers {
            switch eyes {
            case .normal:
                let e = oval(cx, y, r, r)
                fill(e, 0xFFFFFF)
                stroke(e, ink, 1)
                fill(oval(cx + 0.7, y + 0.7, pupil, pupil), ink)
            case .wide:
                let e = oval(cx, y, r + 0.4, r + 0.4)
                fill(e, 0xFFFFFF)
                stroke(e, ink, 1)
                fill(oval(cx, y, 0.8, 0.8), ink)
            case .happy:
                stroke(curve((cx - 2.8, y + 0.4), (cx, y - 2.6), (cx + 2.8, y + 0.4)), ink, 1.3)
            case .closed:
                stroke(curve((cx - 2.6, y), (cx, y + 1.6), (cx + 2.6, y)), ink, 1.2)
            case .dizzy:
                stroke(line((cx - 1.8, y - 1.8), (cx + 1.8, y + 1.8)), ink, 1.2)
                stroke(line((cx - 1.8, y + 1.8), (cx + 1.8, y - 1.8)), ink, 1.2)
            case .squeeze:
                let dir: CGFloat = cx < 14 ? 1 : -1
                let p = UIBezierPath()
                p.move(to: CGPoint(x: cx - 2.2 * dir, y: y - 1.8))
                p.addLine(to: CGPoint(x: cx + 1.8 * dir, y: y))
                p.addLine(to: CGPoint(x: cx - 2.2 * dir, y: y + 1.8))
                stroke(p, ink, 1.3)
            }
        }
    }

    static func drawMouth(_ mouth: Mouth, x: CGFloat, y: CGFloat) {
        switch mouth {
        case .smile:
            stroke(curve((x - 2.5, y - 0.3), (x, y + 1.7), (x + 2.5, y - 0.3)), ink, 1.2)
        case .frown:
            stroke(curve((x - 2.4, y + 0.4), (x, y - 1.2), (x + 2.4, y + 0.4)), ink, 1.2)
        case .grin:
            let p = UIBezierPath()
            p.move(to: CGPoint(x: x - 3.5, y: y - 1.9))
            p.addQuadCurve(to: CGPoint(x: x + 3.5, y: y - 1.9), controlPoint: CGPoint(x: x, y: y - 2.5))
            p.addQuadCurve(to: CGPoint(x: x - 3.5, y: y - 1.9), controlPoint: CGPoint(x: x, y: y + 4.5))
            fill(p, 0x7A1E2E)
            stroke(p, ink, 1)
            fill(oval(x, y + 1.3, 2, 1.2), 0xFF8A9A)
        case .teeth:
            let p = UIBezierPath()
            p.move(to: CGPoint(x: x - 3.6, y: y - 1.6))
            p.addLine(to: CGPoint(x: x + 3.6, y: y - 1.6))
            p.addQuadCurve(to: CGPoint(x: x - 3.6, y: y - 1.6), controlPoint: CGPoint(x: x, y: y + 3.6))
            fill(p, 0xFFFFFF)
            stroke(p, ink, 1)
            for dx in [-2.0, 0.0, 2.0] as [CGFloat] {
                stroke(line((x + dx, y - 1.6), (x + dx, y + 0.4)), ink, 0.6)
            }
        case .oh:
            let o = oval(x, y + 0.4, 2.3, 2.7)
            fill(o, 0x7A1E2E)
            stroke(o, ink, 1)
        case .flat:
            stroke(line((x - 2.2, y), (x + 2.2, y)), ink, 1.2)
        case .wobble:
            let p = UIBezierPath()
            p.move(to: CGPoint(x: x - 3, y: y + 1))
            p.addQuadCurve(to: CGPoint(x: x, y: y - 1), controlPoint: CGPoint(x: x - 1.5, y: y - 1.5))
            p.addQuadCurve(to: CGPoint(x: x + 3, y: y + 1), controlPoint: CGPoint(x: x + 1.5, y: y - 1.5))
            p.addQuadCurve(to: CGPoint(x: x - 3, y: y + 1), controlPoint: CGPoint(x: x, y: y + 3))
            fill(p, 0x7A1E2E)
            stroke(p, ink, 1)
        case .small:
            let o = oval(x, y, 1.1, 1.3)
            fill(o, 0x7A1E2E)
            stroke(o, ink, 0.8)
        }
    }

    static func withHat(_ ctx: CGContext, _ hat: (dx: CGFloat, dy: CGFloat, angle: CGFloat), pivot: CGPoint, _ draw: () -> Void) {
        ctx.saveGState()
        ctx.translateBy(x: pivot.x + hat.dx, y: pivot.y + hat.dy)
        ctx.rotate(by: hat.angle * .pi / 180)
        ctx.translateBy(x: -pivot.x, y: -pivot.y)
        draw()
        ctx.restoreGState()
    }

    static func drawSootHair(top: CGFloat) {
        let xs: [CGFloat] = [8, 11, 14, 17, 20]
        for (i, x) in xs.enumerated() {
            let tilt = CGFloat(i - 2) * 1.2
            let p = UIBezierPath()
            p.move(to: CGPoint(x: x, y: top + 2))
            p.addLine(to: CGPoint(x: x + tilt * 0.5 - 0.8, y: top - 1.5))
            p.addLine(to: CGPoint(x: x + tilt + 0.6, y: top - 3))
            stroke(p, 0x2A2A33, 1.3)
        }
    }

    // MARK: Bricolo

    static func drawBricolo(_ ctx: CGContext, _ l: Look) {
        let bodyTop: UInt32 = l.soot ? 0x3E5E5B : 0x5BE6DA
        let bodyBottom: UInt32 = l.soot ? 0x1E2E2D : 0x1FA89E
        let feetColor: UInt32 = l.soot ? 0x1E2E2D : 0x178A82
        for cx in [9.5, 18.5] as [CGFloat] {
            let foot = oval(cx, 29.5, 3.4, 2)
            fill(foot, feetColor)
            stroke(foot, ink, 1.2)
        }
        drawArms(l.arms, color: bodyBottom, width: 2.6, left: 4, right: 24, y: 21)
        let body = oval(14, 21, 11, 8.6)
        gradient(ctx, body, bodyTop, bodyBottom, 12.4, 29.6)
        stroke(body, ink, 1.5)
        if l.soot {
            for (x, y, r) in [(9.0, 23.0, 2.2), (19.0, 25.0, 1.8), (16.0, 14.5, 1.6)] as [(CGFloat, CGFloat, CGFloat)] {
                fill(oval(x, y, r, r * 0.8), 0x000000, alpha: 0.35)
            }
            drawSootHair(top: 12.4)
        }
        drawEyes(l.eyes, centers: [10, 18], y: 18.2, r: 3.3, pupil: 1.5)
        drawMouth(l.mouth, x: 14, y: 24.5)
        if l.tears { drawTears(eyes: [10, 18], y: 19.5) }
        if let hat = l.hat {
            withHat(ctx, hat, pivot: CGPoint(x: 14, y: 15)) {
                let dome = UIBezierPath()
                dome.move(to: CGPoint(x: 2.5, y: 15))
                dome.addCurve(to: CGPoint(x: 25.5, y: 15), controlPoint1: CGPoint(x: 3, y: 6), controlPoint2: CGPoint(x: 25, y: 6))
                dome.close()
                gradient(ctx, dome, 0xFFB766, 0xE07A1F, 7, 15)
                stroke(dome, ink, 1.5)
                fill(UIBezierPath(rect: CGRect(x: 12.6, y: 7.2, width: 2.8, height: 7.8)), 0xFFD08F, alpha: 0.8)
                let brim = oval(14, 15, 13.2, 2.1)
                fill(brim, 0xE07A1F)
                stroke(brim, ink, 1.3)
            }
        }
        if l.sweat {
            let drop = UIBezierPath()
            drop.move(to: CGPoint(x: 26, y: 9))
            drop.addQuadCurve(to: CGPoint(x: 26, y: 12.2), controlPoint: CGPoint(x: 28, y: 11.6))
            drop.addQuadCurve(to: CGPoint(x: 26, y: 9), controlPoint: CGPoint(x: 24, y: 11.6))
            fill(drop, 0x8FE9FF)
        }
    }

    // MARK: Ronchon

    static func drawRonchon(_ ctx: CGContext, _ l: Look) {
        let bodyTop: UInt32 = l.soot ? 0x40324C : 0x9468B6
        let bodyBottom: UInt32 = l.soot ? 0x1E1626 : 0x5A3878
        let feet = UIBezierPath()
        for (a, b, c) in [((6.5, 28.5), (3.0, 31.0), (11.0, 31.0)), ((21.5, 28.5), (25.0, 31.0), (17.0, 31.0))] as [((CGFloat, CGFloat), (CGFloat, CGFloat), (CGFloat, CGFloat))] {
            feet.move(to: CGPoint(x: a.0, y: a.1))
            feet.addLine(to: CGPoint(x: b.0, y: b.1))
            feet.addLine(to: CGPoint(x: c.0, y: c.1))
            feet.close()
        }
        fill(feet, 0x3C2350)
        stroke(feet, ink, 1.1)
        drawArms(l.arms, color: bodyBottom, width: 2.4, left: 5, right: 23, y: 21)
        let body = UIBezierPath()
        body.move(to: CGPoint(x: 14, y: 9))
        body.addCurve(to: CGPoint(x: 23.6, y: 20.5), controlPoint1: CGPoint(x: 20, y: 9), controlPoint2: CGPoint(x: 22.6, y: 14))
        body.addCurve(to: CGPoint(x: 14, y: 30), controlPoint1: CGPoint(x: 24.6, y: 27.5), controlPoint2: CGPoint(x: 20, y: 30))
        body.addCurve(to: CGPoint(x: 4.4, y: 20.5), controlPoint1: CGPoint(x: 8, y: 30), controlPoint2: CGPoint(x: 3.4, y: 27.5))
        body.addCurve(to: CGPoint(x: 14, y: 9), controlPoint1: CGPoint(x: 5.4, y: 14), controlPoint2: CGPoint(x: 8, y: 9))
        body.close()
        gradient(ctx, body, bodyTop, bodyBottom, 9, 30)
        stroke(body, ink, 1.5)
        fill(oval(14, 24.5, 6, 4.3), l.soot ? 0x6E5A7A : 0xC9A8E0)
        if l.soot {
            for (x, y, r) in [(9.0, 19.0, 1.8), (18.5, 22.0, 2.0)] as [(CGFloat, CGFloat, CGFloat)] {
                fill(oval(x, y, r, r * 0.8), 0x000000, alpha: 0.35)
            }
            drawSootHair(top: 9)
        }
        drawEyes(l.eyes, centers: [11.4, 16.6], y: 15.6, r: 2.3, pupil: 1.1)
        // Le sourcil unique dit l'humeur : froncé par défaut, levé dans la panique, triste en larmes.
        let brow: UIBezierPath
        switch l.eyes {
        case .wide: brow = curve((7.8, 12), (14, 8.6), (20.2, 12))
        case .squeeze, .dizzy:
            brow = UIBezierPath()
            brow.move(to: CGPoint(x: 7.8, y: 13))
            brow.addLine(to: CGPoint(x: 14, y: 10.8))
            brow.addLine(to: CGPoint(x: 20.2, y: 13))
        default:
            brow = UIBezierPath()
            brow.move(to: CGPoint(x: 7.8, y: 12.4))
            brow.addLine(to: CGPoint(x: 14, y: 14.4))
            brow.addLine(to: CGPoint(x: 20.2, y: 12.4))
        }
        stroke(brow, 0x1A0E26, 2.4)
        drawMouth(l.mouth, x: 14, y: 21)
        if l.tears { drawTears(eyes: [11.4, 16.6], y: 17) }
        if let hat = l.hat {
            withHat(ctx, hat, pivot: CGPoint(x: 14, y: 6)) {
                let pot = UIBezierPath(roundedRect: CGRect(x: 7, y: 3.2, width: 14, height: 6.6), cornerRadius: 1.6)
                gradient(ctx, pot, 0xC3CAD8, 0x7C859A, 3.2, 9.8)
                stroke(pot, ink, 1.3)
                let rim = UIBezierPath(roundedRect: CGRect(x: 6.2, y: 2.4, width: 15.6, height: 2), cornerRadius: 1)
                fill(rim, 0xDDE2EC)
                stroke(rim, ink, 1)
                let handle = UIBezierPath(roundedRect: CGRect(x: 21.5, y: 4.8, width: 6.2, height: 1.9), cornerRadius: 0.9)
                fill(handle, 0x5A3A22)
                stroke(handle, ink, 0.8)
            }
        }
    }

    // MARK: Accessoires

    static func drawTears(eyes: [CGFloat], y: CGFloat) {
        for cx in eyes {
            let dir: CGFloat = cx < 14 ? -1 : 1
            let stream = curve((cx, y), (cx + dir * 6, y - 4), (cx + dir * 9, y + 8))
            stroke(stream, 0x8FE9FF, 1.6)
            fill(oval(cx + dir * 9, y + 9, 1.2, 1.5), 0x8FE9FF)
        }
    }

    /// Le parachute est un caleçon à pois, bien sûr.
    static func drawParachute(_ faction: Faction) {
        let canopy = UIBezierPath()
        canopy.move(to: CGPoint(x: -2, y: -1))
        canopy.addCurve(to: CGPoint(x: 30, y: -1), controlPoint1: CGPoint(x: 0, y: -12), controlPoint2: CGPoint(x: 28, y: -12))
        canopy.addQuadCurve(to: CGPoint(x: 14, y: -2), controlPoint: CGPoint(x: 22, y: 1))
        canopy.addQuadCurve(to: CGPoint(x: -2, y: -1), controlPoint: CGPoint(x: 6, y: 1))
        canopy.close()
        fill(canopy, 0xFFFFFF)
        for (x, y) in [(4.0, -4.0), (10.0, -7.5), (18.0, -7.5), (24.0, -4.0), (14.0, -4.5)] as [(CGFloat, CGFloat)] {
            fill(oval(x, y, 1.3, 1.3), 0xFF6B5E)
        }
        stroke(canopy, ink, 1.2)
        let hands: [(CGFloat, CGFloat)] = faction == .bricolo ? [(1.5, 11.5), (26.5, 11.5)] : [(2.5, 11.5), (25.5, 11.5)]
        stroke(line((-1.5, -1), hands[0]), ink, 0.6)
        stroke(line((29.5, -1), hands[1]), ink, 0.6)
    }

    /// Le drapeau blanc de la reddition : un caleçon au bout d'un bâton.
    static func drawFlag() {
        stroke(line((26.5, 0), (26.5, 14)), 0x5A3A22, 1.4)
        let shorts = UIBezierPath()
        shorts.move(to: CGPoint(x: 27, y: 0.5))
        shorts.addLine(to: CGPoint(x: 33, y: 0.5))
        shorts.addLine(to: CGPoint(x: 33, y: 6.5))
        shorts.addLine(to: CGPoint(x: 30.5, y: 6.5))
        shorts.addLine(to: CGPoint(x: 30, y: 4))
        shorts.addLine(to: CGPoint(x: 29.5, y: 6.5))
        shorts.addLine(to: CGPoint(x: 27, y: 6.5))
        shorts.close()
        fill(shorts, 0xFFFFFF)
        stroke(shorts, ink, 0.9)
        fill(oval(30, 2.5, 0.9, 0.9), 0xFF6B5E)
    }
}

extension Art {
    /// Couronne du chef Ronchon, perché sur le Colosse.
    static let crown = texture("crown", size: CGSize(width: 14, height: 9)) { _, _ in
        let p = UIBezierPath()
        p.move(to: CGPoint(x: 1, y: 8))
        p.addLine(to: CGPoint(x: 1, y: 2))
        p.addLine(to: CGPoint(x: 4.5, y: 5))
        p.addLine(to: CGPoint(x: 7, y: 1))
        p.addLine(to: CGPoint(x: 9.5, y: 5))
        p.addLine(to: CGPoint(x: 13, y: 2))
        p.addLine(to: CGPoint(x: 13, y: 8))
        p.close()
        Sketch.fill(p, 0xFFD772)
        Sketch.stroke(p, Sketch.ink, 1)
    }

    private static var creatureImages: [String: UIImage] = [:]

    /// Image d'une créature, aussi utilisée telle quelle par l'écran de fin en SwiftUI.
    static func creatureImage(_ faction: Faction, _ pose: CreaturePose) -> UIImage {
        let key = "\(faction)-\(pose)"
        if let cached = creatureImages[key] { return cached }
        let format = UIGraphicsImageRendererFormat()
        format.scale = 3
        format.opaque = false
        let image = UIGraphicsImageRenderer(size: Sketch.canvas, format: format).image { renderer in
            Sketch.draw(renderer.cgContext, faction, pose)
        }
        creatureImages[key] = image
        return image
    }

    static func creature(_ faction: Faction, _ pose: CreaturePose) -> SKTexture {
        texture("creature-\(faction)-\(pose)", size: Sketch.canvas) { ctx, _ in
            Sketch.draw(ctx, faction, pose)
        }
    }
}

// MARK: - Nœud animé

final class CreatureNode: SKNode {
    /// Taille à l'écran de la toile entière : le corps fait environ 18 × 21 points.
    static let size = CGSize(width: 36 * 0.65, height: 44 * 0.65)
    /// Point de la toile qui tombe sur la position du nœud : le centre du corps.
    static let anchor = CGPoint(x: 0.5, y: 18.0 / 44.0)

    let faction: Faction
    private(set) var pose: CreaturePose
    let body: SKSpriteNode

    init(_ faction: Faction, pose: CreaturePose = .stand) {
        self.faction = faction
        self.pose = pose
        body = SKSpriteNode(texture: Art.creature(faction, pose), size: CreatureNode.size)
        body.anchorPoint = CreatureNode.anchor
        super.init()
        isUserInteractionEnabled = false
        addChild(body)
        CreatureCensus.alive += 1
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) n'est pas utilisé")
    }

    deinit {
        CreatureCensus.alive -= 1
    }

    /// Tourne la créature vers la gauche ou la droite sans retourner ses accessoires de façon gênante.
    func face(left: Bool) {
        body.xScale = left ? -1 : 1
    }

    func setPose(_ new: CreaturePose) {
        guard new != pose else { return }
        pose = new
        body.texture = Art.creature(faction, new)
    }

    /// Léger balancement en boucle.
    func idle() {
        body.removeAction(forKey: "idle")
        body.position = .zero
        let up = SKAction.moveBy(x: 0, y: 1.2, duration: 0.35)
        up.timingMode = .easeInEaseOut
        let loop = SKAction.repeatForever(.sequence([up, up.reversed()]))
        body.run(.sequence([.wait(forDuration: Double.random(in: 0...0.4)), loop]), withKey: "idle")
    }

    func stopIdle() {
        body.removeAction(forKey: "idle")
        body.position = .zero
    }

    func hop(height: CGFloat = 8, then next: CreaturePose? = nil, completion: (() -> Void)? = nil) {
        stopIdle()
        let up = SKAction.moveBy(x: 0, y: height, duration: 0.12)
        up.timingMode = .easeOut
        let down = SKAction.moveBy(x: 0, y: -height, duration: 0.12)
        down.timingMode = .easeIn
        body.run(.sequence([up, down, .run { [weak self] in
            if let next { self?.setPose(next) }
            completion?()
        }]), withKey: "hop")
    }

    /// Secoue la tête de gauche à droite (« nan nan nan »).
    func shakeHead() {
        let left = SKAction.rotate(toAngle: 0.25, duration: 0.07)
        let right = SKAction.rotate(toAngle: -0.25, duration: 0.07)
        body.run(.sequence([left, right, left, right, left, right, .rotate(toAngle: 0, duration: 0.07)]), withKey: "shake")
    }

    /// Petite danse sur place : sauts en se retournant à chaque fois, puis retour au repos.
    func dance(times: Int = 3, pose dancePose: CreaturePose = .cheer, then next: CreaturePose = .stand) {
        stopIdle()
        setPose(dancePose)
        var steps: [SKAction] = []
        for i in 0..<times {
            let up = SKAction.moveBy(x: 0, y: 6, duration: 0.1)
            up.timingMode = .easeOut
            let down = SKAction.moveBy(x: 0, y: -6, duration: 0.1)
            down.timingMode = .easeIn
            steps.append(.run { [weak self] in self?.face(left: i % 2 == 0) })
            steps.append(contentsOf: [up, down])
        }
        steps.append(.run { [weak self] in
            self?.face(left: false)
            self?.setPose(next)
            self?.idle()
        })
        body.run(.sequence(steps), withKey: "dance")
    }

    /// Court vers `point` en se dandinant, s'efface et se retire de la scène.
    func runAway(to point: CGPoint, duration: Double = 1.2, pose runPose: CreaturePose = .panic) {
        stopIdle()
        removeAction(forKey: "move")
        setPose(runPose)
        face(left: point.x < position.x)
        let waddle = SKAction.repeatForever(.sequence([.rotate(toAngle: 0.18, duration: 0.08), .rotate(toAngle: -0.18, duration: 0.08)]))
        body.run(waddle, withKey: "waddle")
        let move = SKAction.move(to: point, duration: duration)
        run(.sequence([move, .fadeOut(withDuration: 0.2), .removeFromParent()]), withKey: "move")
    }

    /// Vol plané en cloche jusqu'à `point`, avec vrille facultative.
    func eject(to point: CGPoint, height: CGFloat, duration: Double = 0.7, spin: Bool, completion: @escaping () -> Void) {
        stopIdle()
        removeAction(forKey: "move")
        let start = position
        let arc = SKAction.customAction(withDuration: duration) { node, elapsed in
            let t = CGFloat(elapsed) / CGFloat(duration)
            node.position = CGPoint(x: start.x + (point.x - start.x) * t,
                                    y: start.y + (point.y - start.y) * t + 4 * height * t * (1 - t))
        }
        if spin {
            body.run(.rotate(byAngle: .pi * 4 * (point.x < start.x ? 1 : -1), duration: duration), withKey: "spin")
        }
        run(.sequence([arc, .run { [weak self] in
            self?.body.zRotation = 0
            completion()
        }]), withKey: "move")
    }
}
