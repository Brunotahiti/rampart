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

    // MARK: Pièces

    /// Les pièces animées séparément. Toutes sont dessinées sur la toile entière, au même
    /// repère : posées l'une sur l'autre au même point, elles reforment la créature.
    enum Part: Hashable {
        case body(CreaturePose), foot(Int), eyes(Eyes), pupils(wide: Bool), brow(Eyes), hat, stars
    }

    /// Centre des yeux, pivot du chapeau, repère des pieds (dans le repère 28 × 32).
    static func eyeCenter(_ faction: Faction) -> CGPoint { faction == .bricolo ? CGPoint(x: 14, y: 18.2) : CGPoint(x: 14, y: 15.6) }
    static func hatPivot(_ faction: Faction) -> CGPoint { faction == .bricolo ? CGPoint(x: 14, y: 15) : CGPoint(x: 14, y: 6) }
    static let feetPoint = CGPoint(x: 14, y: 31)
    static let headPoint = CGPoint(x: 14, y: 6)

    static func eyeCenters(_ faction: Faction) -> [CGFloat] { faction == .bricolo ? [10, 18] : [11.4, 16.6] }
    static func eyeRadius(_ faction: Faction) -> CGFloat { faction == .bricolo ? 3.3 : 2.3 }
    static func pupilRadius(_ faction: Faction) -> CGFloat { faction == .bricolo ? 1.5 : 1.1 }

    static func drawPart(_ ctx: CGContext, _ faction: Faction, _ part: Part) {
        ctx.translateBy(x: origin.x, y: origin.y)
        switch part {
        case .body(let pose):
            let l = look(faction, pose)
            if l.parachute { drawParachute(faction) }
            if faction == .bricolo { drawBricoloBody(ctx, l) } else { drawRonchonBody(ctx, l) }
            if l.flag { drawFlag() }
        case .foot(let side):
            drawFoot(faction, side)
        case .eyes(let style):
            let e = eyeCenter(faction)
            drawEyes(style, centers: eyeCenters(faction), y: e.y, r: eyeRadius(faction))
        case .pupils(let wide):
            let e = eyeCenter(faction)
            let r = wide ? 0.8 : pupilRadius(faction)
            for cx in eyeCenters(faction) { fill(oval(cx, e.y, r, r), ink) }
        case .brow(let style):
            if faction == .ronchon { drawBrow(style) }
        case .hat:
            if faction == .bricolo { drawHelmet(ctx) } else { drawPot(ctx) }
        case .stars:
            for (x, y) in [(6.0, 7.0), (14.0, 4.0), (22.0, 7.0)] as [(CGFloat, CGFloat)] {
                let s = star(x, y, 2.4)
                fill(s, 0xFFD772)
                stroke(s, ink, 0.6)
            }
        }
    }

    /// La créature d'une seule pièce, pour l'écran de fin en SwiftUI.
    static func drawWhole(_ ctx: CGContext, _ faction: Faction, _ pose: CreaturePose) {
        let l = look(faction, pose)
        let layers: [Part] = [.foot(0), .foot(1), .body(pose), .eyes(l.eyes)]
            + (l.eyes == .normal || l.eyes == .wide ? [.pupils(wide: l.eyes == .wide)] : [])
            + [.brow(l.eyes)]
        for part in layers {
            ctx.saveGState()
            if case .pupils = part, l.eyes == .normal { ctx.translateBy(x: 0.7, y: 0.7) }
            drawPart(ctx, faction, part)
            ctx.restoreGState()
        }
        if let hat = l.hat {
            ctx.saveGState()
            ctx.translateBy(x: origin.x, y: origin.y)
            withHat(ctx, hat, pivot: hatPivot(faction)) {
                ctx.translateBy(x: -origin.x, y: -origin.y)
                drawPart(ctx, faction, .hat)
            }
            ctx.restoreGState()
        }
        if l.stars {
            ctx.saveGState()
            drawPart(ctx, faction, .stars)
            ctx.restoreGState()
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

    /// Les yeux sans pupilles quand elles sont animées à part (`normal`, `wide`) ; complets sinon.
    static func drawEyes(_ eyes: Eyes, centers: [CGFloat], y: CGFloat, r: CGFloat) {
        for cx in centers {
            switch eyes {
            case .normal, .wide:
                let radius = eyes == .wide ? r + 0.4 : r
                let e = oval(cx, y, radius, radius)
                fill(e, 0xFFFFFF)
                stroke(e, ink, 1)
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

    static func drawBricoloBody(_ ctx: CGContext, _ l: Look) {
        let bodyTop: UInt32 = l.soot ? 0x3E5E5B : 0x5BE6DA
        let bodyBottom: UInt32 = l.soot ? 0x1E2E2D : 0x1FA89E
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
        drawMouth(l.mouth, x: 14, y: 24.5)
        if l.tears { drawTears(eyes: [10, 18], y: 19.5) }
        if l.sweat {
            let drop = UIBezierPath()
            drop.move(to: CGPoint(x: 26, y: 9))
            drop.addQuadCurve(to: CGPoint(x: 26, y: 12.2), controlPoint: CGPoint(x: 28, y: 11.6))
            drop.addQuadCurve(to: CGPoint(x: 26, y: 9), controlPoint: CGPoint(x: 24, y: 11.6))
            fill(drop, 0x8FE9FF)
        }
    }

    static func drawHelmet(_ ctx: CGContext) {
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

    static func drawFoot(_ faction: Faction, _ side: Int) {
        if faction == .bricolo {
            let foot = oval(side == 0 ? 9.5 : 18.5, 29.5, 3.4, 2)
            fill(foot, 0x178A82)
            stroke(foot, ink, 1.2)
        } else {
            let p = UIBezierPath()
            let pts: [(CGFloat, CGFloat)] = side == 0 ? [(6.5, 28.5), (3, 31), (11, 31)] : [(21.5, 28.5), (25, 31), (17, 31)]
            p.move(to: CGPoint(x: pts[0].0, y: pts[0].1))
            p.addLine(to: CGPoint(x: pts[1].0, y: pts[1].1))
            p.addLine(to: CGPoint(x: pts[2].0, y: pts[2].1))
            p.close()
            fill(p, 0x3C2350)
            stroke(p, ink, 1.1)
        }
    }

    // MARK: Ronchon

    static func drawRonchonBody(_ ctx: CGContext, _ l: Look) {
        let bodyTop: UInt32 = l.soot ? 0x40324C : 0x9468B6
        let bodyBottom: UInt32 = l.soot ? 0x1E1626 : 0x5A3878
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
        drawMouth(l.mouth, x: 14, y: 21)
        if l.tears { drawTears(eyes: [11.4, 16.6], y: 17) }
    }

    /// Le sourcil unique dit l'humeur : froncé par défaut, levé dans la panique, triste en larmes.
    static func drawBrow(_ eyes: Eyes) {
        let brow: UIBezierPath
        switch eyes {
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
    }

    static func drawPot(_ ctx: CGContext) {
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

    /// Image d'une créature d'une seule pièce, pour l'écran de fin en SwiftUI.
    static func creatureImage(_ faction: Faction, _ pose: CreaturePose) -> UIImage {
        let key = "\(faction)-\(pose)"
        if let cached = creatureImages[key] { return cached }
        let format = UIGraphicsImageRendererFormat()
        format.scale = 3
        format.opaque = false
        let image = UIGraphicsImageRenderer(size: Sketch.canvas, format: format).image { renderer in
            Sketch.drawWhole(renderer.cgContext, faction, pose)
        }
        creatureImages[key] = image
        return image
    }

    fileprivate static func creaturePart(_ faction: Faction, _ part: Sketch.Part) -> SKTexture {
        texture("creature-\(faction)-\(part)", size: Sketch.canvas) { ctx, _ in
            Sketch.drawPart(ctx, faction, part)
        }
    }
}

// MARK: - Nœud animé

/// Une créature en pièces détachées, animée selon les principes du dessin animé :
/// anticipation, écrasement et étirement, chapeau qui suit en retard, yeux vivants.
final class CreatureNode: SKNode {
    static let scale: CGFloat = 0.65
    /// Taille à l'écran de la toile entière : le corps fait environ 18 × 21 points.
    static let size = CGSize(width: 36 * scale, height: 44 * scale)
    /// Le corps pivote et s'écrase depuis les pieds ; ce décalage garde la position du nœud
    /// au centre du corps.
    static let rootBase = CGPoint(x: 0, y: -(41 - 26) * scale)

    let faction: Faction
    private(set) var pose: CreaturePose
    /// Sens gauche/droite et vrilles, autour du centre.
    private let flip = SKNode()
    /// Écrasement et étirement, pivot aux pieds.
    let body = SKNode()
    private let shape: SKSpriteNode
    private let feet: [SKSpriteNode]
    private let eyes = SKNode()
    private let eyeSprite: SKSpriteNode
    private let pupils: SKSpriteNode
    private let brow: SKSpriteNode
    /// Casque ou casserole : une pièce à part, qui rebondit et s'envole. Trois étages, chacun
    /// seul maître de sa position, pour que les gags ne décalent jamais le chapeau : `hatMount`
    /// le pose selon l'humeur (déplacements absolus), `hatShake` tremble dans la panique, et
    /// `hat` porte les gags (rebonds, vrilles, envol), toujours relatifs et de somme nulle.
    private let hatMount = SKNode()
    private let hatShake = SKNode()
    let hat: SKSpriteNode
    private let stars: SKSpriteNode
    private var hatGone = false
    private var pupilRest = CGPoint.zero
    private var lookingUntil: TimeInterval = 0

    private var reduceEffects: Bool { ProgressStore.shared.data.settings.reduceEffects }
    private var now: TimeInterval { ProcessInfo.processInfo.systemUptime }

    /// Point du dessin (repère 28 × 32) exprimé dans le repère de `body`.
    private static func local(_ c: CGPoint) -> CGPoint {
        CGPoint(x: (c.x + Sketch.origin.x - 18) * scale, y: (41 - (c.y + Sketch.origin.y)) * scale)
    }

    private static func sprite(_ texture: SKTexture, anchor c: CGPoint) -> SKSpriteNode {
        let node = SKSpriteNode(texture: texture, size: size)
        node.anchorPoint = CGPoint(x: (c.x + Sketch.origin.x) / Sketch.canvas.width,
                                   y: 1 - (c.y + Sketch.origin.y) / Sketch.canvas.height)
        return node
    }

    init(_ faction: Faction, pose: CreaturePose = .stand) {
        self.faction = faction
        self.pose = pose
        let feetPoint = Sketch.feetPoint
        feet = (0..<2).map { CreatureNode.sprite(Art.creaturePart(faction, .foot($0)), anchor: feetPoint) }
        shape = CreatureNode.sprite(Art.creaturePart(faction, .body(pose)), anchor: feetPoint)
        let eyeCenter = Sketch.eyeCenter(faction)
        eyeSprite = CreatureNode.sprite(Art.creaturePart(faction, .eyes(.normal)), anchor: eyeCenter)
        pupils = CreatureNode.sprite(Art.creaturePart(faction, .pupils(wide: false)), anchor: eyeCenter)
        brow = CreatureNode.sprite(Art.creaturePart(faction, .brow(.normal)), anchor: feetPoint)
        hat = CreatureNode.sprite(Art.creaturePart(faction, .hat), anchor: Sketch.hatPivot(faction))
        stars = CreatureNode.sprite(Art.creaturePart(faction, .stars), anchor: Sketch.headPoint)
        super.init()
        isUserInteractionEnabled = false

        addChild(flip)
        body.position = CreatureNode.rootBase
        flip.addChild(body)
        for foot in feet { body.addChild(foot) }
        shape.zPosition = 1
        body.addChild(shape)
        eyes.position = CreatureNode.local(eyeCenter)
        eyes.zPosition = 2
        eyes.addChild(eyeSprite)
        pupils.zPosition = 0.1
        eyes.addChild(pupils)
        body.addChild(eyes)
        brow.zPosition = 3
        brow.isHidden = faction == .bricolo
        body.addChild(brow)
        hatMount.zPosition = 4
        body.addChild(hatMount)
        hatMount.addChild(hatShake)
        hatShake.addChild(hat)
        stars.position = CreatureNode.local(Sketch.headPoint)
        stars.zPosition = 5
        body.addChild(stars)

        apply(pose, animated: false)
        startEyes()
        CreatureCensus.alive += 1
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) n'est pas utilisé")
    }

    deinit {
        CreatureCensus.alive -= 1
    }

    // MARK: Poses

    func face(left: Bool) {
        flip.xScale = left ? -1 : 1
    }

    func setPose(_ new: CreaturePose) {
        guard new != pose else { return }
        pose = new
        apply(new, animated: true)
        // Petit « pop » de transition, sauf en plein saut.
        if body.action(forKey: "hop") == nil, body.action(forKey: "dance") == nil {
            body.run(.sequence([.scaleX(to: 1.12, y: 0.9, duration: 0.05), .scaleX(to: 1, y: 1, duration: 0.09)]), withKey: "pop")
        }
    }

    private func apply(_ pose: CreaturePose, animated: Bool) {
        let look = Sketch.look(faction, pose)
        shape.texture = Art.creaturePart(faction, .body(pose))
        eyeSprite.texture = Art.creaturePart(faction, .eyes(look.eyes))
        let hasPupils = look.eyes == .normal || look.eyes == .wide
        pupils.isHidden = !hasPupils
        if hasPupils { pupils.texture = Art.creaturePart(faction, .pupils(wide: look.eyes == .wide)) }
        pupilRest = look.eyes == .normal ? CGPoint(x: 0.45, y: -0.45) : .zero
        pupils.removeAction(forKey: "jitter")
        pupils.removeAction(forKey: "look")
        pupils.position = pupilRest
        if pose == .panic {
            // Les yeux affolés partent dans tous les sens.
            let dart = SKAction.sequence([.run { [weak self] in
                guard let self else { return }
                self.pupils.position = CGPoint(x: CGFloat.random(in: -0.9...0.9), y: CGFloat.random(in: -0.9...0.9))
            }, .wait(forDuration: 0.09)])
            pupils.run(.repeatForever(dart), withKey: "jitter")
        }
        if faction == .ronchon { brow.texture = Art.creaturePart(faction, .brow(look.eyes)) }
        eyes.yScale = 1

        stars.isHidden = !look.stars
        if look.stars {
            if stars.action(forKey: "spin") == nil { stars.run(.repeatForever(.rotate(byAngle: -2 * .pi, duration: 1.1)), withKey: "spin") }
        } else {
            stars.removeAction(forKey: "spin")
        }
        setHat(look.hat, animated: animated)
        hatShake.removeAction(forKey: "jitter")
        hatShake.position = .zero
        if pose == .panic, !hatGone {
            let jitter = SKAction.sequence([.moveBy(x: 0, y: 1.5, duration: 0.06), .moveBy(x: 0, y: -1.5, duration: 0.06)])
            hatShake.run(.repeatForever(jitter), withKey: "jitter")
        }
    }

    // MARK: Chapeau

    private func setHat(_ t: (dx: CGFloat, dy: CGFloat, angle: CGFloat)?, animated: Bool) {
        guard let t else {
            // Le chapeau s'envole (explosion, suie).
            guard !hatGone else { return }
            hatGone = true
            hat.removeAllActions()
            guard animated else {
                hat.alpha = 0
                return
            }
            let dir: CGFloat = Bool.random() ? 1 : -1
            hat.run(.group([.moveBy(x: dir * 10, y: 30, duration: 0.45), .rotate(byAngle: dir * .pi * 3, duration: 0.45),
                            .fadeOut(withDuration: 0.45)]), withKey: "hat")
            return
        }
        let base = CreatureNode.local(Sketch.hatPivot(faction)) + CGPoint(x: t.dx * CreatureNode.scale, y: -t.dy * CreatureNode.scale)
        let angle = -t.angle * .pi / 180
        if hatGone {
            // Il retombe du ciel sur la tête, avec un rebond.
            hatGone = false
            hatMount.removeAction(forKey: "hat")
            hatMount.position = base
            hatMount.zRotation = angle
            hat.removeAllActions()
            hat.position = CGPoint(x: 0, y: 26)
            hat.zRotation = 0
            hat.alpha = 1
            let drop = SKAction.move(to: .zero, duration: 0.22)
            drop.timingMode = .easeIn
            hat.run(.sequence([drop, bounceAction()]), withKey: "hat")
        } else if animated {
            let move = SKAction.move(to: base, duration: 0.12)
            move.timingMode = .easeOut
            hatMount.run(.group([move, .rotate(toAngle: angle, duration: 0.12, shortestUnitArc: true)]), withKey: "hat")
        } else {
            hatMount.removeAction(forKey: "hat")
            hatMount.position = base
            hatMount.zRotation = angle
        }
    }

    private func bounceAction() -> SKAction {
        let down = SKAction.moveBy(x: 0, y: -1.8, duration: 0.04)
        let up = SKAction.moveBy(x: 0, y: 1.8, duration: 0.12)
        up.timingMode = .easeOut
        let wobble = SKAction.sequence([.rotate(byAngle: 0.14, duration: 0.05), .rotate(byAngle: -0.24, duration: 0.08),
                                        .rotate(byAngle: 0.1, duration: 0.07)])
        return .group([.sequence([down, up]), wobble])
    }

    /// Vrai pendant l'envol ou la retombée du chapeau : aucun autre gag ne s'y ajoute.
    private var hatBusy: Bool { hatGone || hat.action(forKey: "hat") != nil }

    /// Le chapeau tressaute à l'atterrissage.
    func hatBounce() {
        guard !hatBusy else { return }
        hat.run(bounceAction(), withKey: "bounce")
    }

    /// Le chapeau saute en vrillant, puis retombe sur la tête.
    func popHat() {
        guard !hatBusy, hat.action(forKey: "pop") == nil else { return }
        let up = SKAction.moveBy(x: 0, y: 14, duration: 0.18)
        up.timingMode = .easeOut
        let down = SKAction.moveBy(x: 0, y: -14, duration: 0.18)
        down.timingMode = .easeIn
        hat.run(.sequence([.group([.sequence([up, down]), .rotate(byAngle: 2 * .pi, duration: 0.36)]), bounceAction()]), withKey: "pop")
    }

    // MARK: Yeux

    private func startEyes() {
        let blink = SKAction.sequence([.wait(forDuration: 3, withRange: 3), .run { [weak self] in self?.blink() }])
        eyes.run(.repeatForever(blink), withKey: "blink")
        let glance = SKAction.sequence([.wait(forDuration: 2.6, withRange: 3), .run { [weak self] in self?.glance() }])
        pupils.run(.repeatForever(glance), withKey: "glance")
    }

    private func blink() {
        guard !pupils.isHidden else { return }
        eyes.run(.sequence([.scaleY(to: 0.1, duration: 0.05), .scaleY(to: 1, duration: 0.07)]), withKey: "blinkOnce")
    }

    /// Coup d'œil au hasard, puis retour.
    private func glance() {
        guard !pupils.isHidden, pose != .panic, now >= lookingUntil else { return }
        let target = Bool.random() ? pupilRest : CGPoint(x: CGFloat.random(in: -0.9...0.9), y: CGFloat.random(in: -0.6...0.6))
        pupils.run(.move(to: target, duration: 0.08), withKey: "look")
    }

    /// Regarde vers `p`, donné dans le repère de `space`. Le sourcil des Ronchons se lève.
    func look(at p: CGPoint, in space: SKNode) {
        guard !pupils.isHidden, pose != .panic else { return }
        let me = space.convert(CGPoint.zero, from: eyes)
        var d = CGPoint(x: p.x - me.x, y: p.y - me.y)
        if flip.xScale < 0 { d.x = -d.x }
        let length = max(1, hypot(d.x, d.y))
        let reach: CGFloat = faction == .bricolo ? 0.95 : 0.7
        pupils.run(.move(to: CGPoint(x: d.x / length * reach, y: d.y / length * reach), duration: 0.06), withKey: "look")
        lookingUntil = now + 1.6
        if faction == .ronchon, brow.action(forKey: "raise") == nil {
            brow.run(.sequence([.moveBy(x: 0, y: 1.3, duration: 0.06), .wait(forDuration: 0.6), .moveBy(x: 0, y: -1.3, duration: 0.15)]),
                     withKey: "raise")
        }
    }

    // MARK: Mouvements

    /// Respiration au repos : le corps gonfle et se tasse doucement.
    func idle() {
        stopIdle()
        let inhale = SKAction.scaleX(to: 0.97, y: 1.04, duration: 0.55)
        inhale.timingMode = .easeInEaseOut
        let exhale = SKAction.scaleX(to: 1, y: 1, duration: 0.55)
        exhale.timingMode = .easeInEaseOut
        body.run(.sequence([.wait(forDuration: Double.random(in: 0...0.5)), .repeatForever(.sequence([inhale, exhale]))]), withKey: "idle")
    }

    func stopIdle() {
        for key in ["idle", "bob"] { body.removeAction(forKey: key) }
        body.position = CreatureNode.rootBase
        body.setScale(1)
        body.zRotation = 0
    }

    /// Un saut complet : tassement d'élan, étirement en l'air, écrasement à l'arrivée.
    private func jump(_ height: CGFloat) -> [SKAction] {
        let f = height < 8 ? 0.75 : 1.0
        let rise = SKAction.moveBy(x: 0, y: height, duration: 0.14 * f)
        rise.timingMode = .easeOut
        let fall = SKAction.moveBy(x: 0, y: -height, duration: 0.13 * f)
        fall.timingMode = .easeIn
        return [
            .scaleX(to: 1.18, y: 0.82, duration: 0.06 * f),
            .run { [weak self] in self?.hatLag() },
            .group([rise, .sequence([.scaleX(to: 0.86, y: 1.16, duration: 0.06 * f), .scaleX(to: 1, y: 1, duration: 0.08 * f)])]),
            .group([fall, .scaleX(to: 0.92, y: 1.08, duration: 0.13 * f)]),
            .run { [weak self] in self?.landed(dust: height >= 8) },
            .scaleX(to: 1.22, y: 0.78, duration: 0.05),
            .scaleX(to: 0.95, y: 1.05, duration: 0.07),
            .scaleX(to: 1, y: 1, duration: 0.07),
        ]
    }

    private func hatLag() {
        guard !hatBusy else { return }
        hat.run(.sequence([.moveBy(x: 0, y: -1.2, duration: 0.05), .moveBy(x: 0, y: 1.2, duration: 0.1)]), withKey: "lag")
    }

    private func landed(dust: Bool) {
        if dust { puff(2) }
        hatBounce()
    }

    func hop(height: CGFloat = 8, then next: CreaturePose? = nil, completion: (() -> Void)? = nil) {
        stopIdle()
        body.removeAction(forKey: "pop")
        body.run(.sequence(jump(height) + [.run { [weak self] in
            if let next { self?.setPose(next) }
            completion?()
        }]), withKey: "hop")
    }

    /// Petite danse : sauts en se retournant à chaque fois, puis retour au repos.
    func dance(times: Int = 3, pose dancePose: CreaturePose = .cheer, then next: CreaturePose = .stand) {
        stopIdle()
        setPose(dancePose)
        var steps: [SKAction] = []
        for i in 0..<times {
            steps.append(.run { [weak self] in self?.face(left: i % 2 == 0) })
            steps.append(contentsOf: jump(6))
        }
        steps.append(.run { [weak self] in
            self?.face(left: false)
            self?.setPose(next)
            self?.idle()
        })
        body.run(.sequence(steps), withKey: "dance")
    }

    /// Secoue la tête (« nan nan nan ») : le corps oscille, le chapeau suit en retard.
    func shakeHead() {
        let left = SKAction.rotate(toAngle: 0.14, duration: 0.07)
        let right = SKAction.rotate(toAngle: -0.14, duration: 0.07)
        body.run(.sequence([left, right, left, right, left, right, .rotate(toAngle: 0, duration: 0.07)]), withKey: "shake")
        if !hatBusy {
            hat.run(.sequence([.wait(forDuration: 0.04), .rotate(byAngle: 0.2, duration: 0.07), .rotate(byAngle: -0.4, duration: 0.14),
                               .rotate(byAngle: 0.4, duration: 0.14), .rotate(byAngle: -0.2, duration: 0.07)]), withKey: "shakeHat")
        }
    }

    /// Balancement de pendule autour du centre (sous le parachute).
    func sway(_ on: Bool) {
        if on {
            flip.run(.repeatForever(.sequence([.rotate(toAngle: 0.15, duration: 0.4), .rotate(toAngle: -0.15, duration: 0.4)])), withKey: "sway")
        } else {
            flip.removeAction(forKey: "sway")
            flip.zRotation = 0
        }
    }

    /// Petits nuages de poussière aux pieds. Ils sont posés sur le décor, pas sur la créature :
    /// en pleine course, ils restent derrière elle.
    func puff(_ count: Int, behind: Bool = false) {
        guard !reduceEffects, let ground = parent else { return }
        let back: CGFloat = flip.xScale < 0 ? 1 : -1
        for i in 0..<count {
            let dust = SKSpriteNode(texture: Art.glow, size: CGSize(width: 9, height: 9))
            dust.color = UIColor(hex: 0xD8D2C4)
            dust.colorBlendFactor = 1
            dust.alpha = 0.75
            dust.zPosition = zPosition - 0.5
            let dir: CGFloat = behind ? back : (i % 2 == 0 ? -1 : 1)
            dust.position = ground.convert(CGPoint(x: dir * 4, y: CreatureNode.rootBase.y + 1), from: self)
            dust.setScale(xScale)
            ground.addChild(dust)
            dust.run(.sequence([.group([.moveBy(x: dir * 10 * xScale, y: 3 * xScale, duration: 0.3), .scale(to: 1.8 * xScale, duration: 0.3),
                                        .fadeOut(withDuration: 0.3)]), .removeFromParent()]))
        }
    }

    /// Court vers `point` : pieds qui alternent, corps penché en avant qui sautille, poussière
    /// derrière. S'efface et se retire de la scène à l'arrivée.
    func runAway(to point: CGPoint, duration: Double = 1.2, pose runPose: CreaturePose = .panic) {
        stopIdle()
        removeAction(forKey: "move")
        setPose(runPose)
        face(left: point.x < position.x)
        body.zRotation = -0.18
        let step = SKAction.sequence([.moveBy(x: 0, y: 2.2, duration: 0.07), .moveBy(x: 0, y: -2.2, duration: 0.07), .wait(forDuration: 0.14)])
        feet[0].run(.repeatForever(step), withKey: "walk")
        feet[1].run(.sequence([.wait(forDuration: 0.14), .repeatForever(step)]), withKey: "walk")
        let up = SKAction.moveBy(x: 0, y: 1.6, duration: 0.07)
        up.timingMode = .easeOut
        let down = SKAction.moveBy(x: 0, y: -1.6, duration: 0.07)
        down.timingMode = .easeIn
        body.run(.repeatForever(.sequence([up, down])), withKey: "bob")
        run(.repeatForever(.sequence([.run { [weak self] in self?.puff(1, behind: true) }, .wait(forDuration: 0.28)])), withKey: "trail")
        run(.sequence([.move(to: point, duration: duration), .fadeOut(withDuration: 0.2), .removeFromParent()]), withKey: "move")
    }

    /// Vol plané en cloche jusqu'à `point` : étiré en l'air, chapeau qui saute, écrasé à l'arrivée.
    func eject(to point: CGPoint, height: CGFloat, duration: Double = 0.7, spin: Bool, completion: @escaping () -> Void) {
        stopIdle()
        removeAction(forKey: "move")
        let start = position
        let arc = SKAction.customAction(withDuration: duration) { node, elapsed in
            let t = CGFloat(elapsed) / CGFloat(duration)
            node.position = CGPoint(x: start.x + (point.x - start.x) * t,
                                    y: start.y + (point.y - start.y) * t + 4 * height * t * (1 - t))
        }
        body.run(.scaleX(to: 0.85, y: 1.18, duration: 0.1), withKey: "pop")
        popHat()
        if spin {
            flip.run(.rotate(byAngle: .pi * 4 * (point.x < start.x ? 1 : -1), duration: duration), withKey: "spin")
        }
        run(.sequence([arc, .run { [weak self] in
            guard let self else { return }
            self.flip.removeAction(forKey: "spin")
            self.flip.zRotation = 0
            self.landed(dust: true)
            self.body.run(.sequence([.scaleX(to: 1.25, y: 0.75, duration: 0.05), .scaleX(to: 0.95, y: 1.05, duration: 0.07),
                                     .scaleX(to: 1, y: 1, duration: 0.07)]), withKey: "pop")
            completion()
        }]), withKey: "move")
    }
}
