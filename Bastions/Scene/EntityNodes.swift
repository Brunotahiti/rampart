import SpriteKit

final class EnemyNode: SKNode {
    private let body: SKSpriteNode
    private let barBack = SKSpriteNode(color: UIColor(hex: 0x0B1030, alpha: 0.8), size: CGSize(width: 32, height: 5))
    private let barFill = SKSpriteNode(color: UIColor(hex: 0xFF6B5E), size: CGSize(width: 30, height: 3))
    private let kind: EnemyKind

    init(enemy: Enemy) {
        kind = enemy.kind
        body = SKSpriteNode(texture: Art.enemy(enemy.kind, armored: enemy.armored))
        super.init()

        if enemy.kind == .airship {
            // L'ombre décalée suggère l'altitude sans changer la position de visée.
            let shadow = SKSpriteNode(texture: Art.glow, size: CGSize(width: 60, height: 30))
            shadow.color = .black
            shadow.colorBlendFactor = 1
            shadow.alpha = 0.3
            shadow.position = CGPoint(x: 10, y: -16)
            addChild(shadow)
            let bob = SKAction.sequence([.moveBy(x: 0, y: 3, duration: 0.9), .moveBy(x: 0, y: -3, duration: 0.9)])
            bob.timingMode = .easeInEaseOut
            body.run(.repeatForever(bob))
        }
        if enemy.kind != .airship {
            // Ombre portée : l'engin est posé sur le sol, pas plaqué dessus.
            let shadow = SKSpriteNode(texture: Art.glow, size: CGSize(width: body.size.width * 1.25, height: body.size.height * 0.9))
            shadow.color = .black
            shadow.colorBlendFactor = 1
            shadow.alpha = 0.4
            shadow.position = CGPoint(x: 4, y: -7)
            shadow.zPosition = -1
            addChild(shadow)
        }
        body.color = .white
        addChild(body)

        let barY: CGFloat = enemy.kind == .colossus ? 52 : 28
        if enemy.kind == .colossus {
            barBack.size = CGSize(width: 62, height: 7)
            barFill.size = CGSize(width: 60, height: 5)
        }
        barBack.position = CGPoint(x: 0, y: barY)
        barBack.zPosition = 2
        barFill.anchorPoint = CGPoint(x: 0, y: 0.5)
        barFill.position = CGPoint(x: -barFill.size.width / 2, y: barY)
        if ProgressStore.shared.data.settings.colorCues ?? false {
            let cue = SKSpriteNode(texture: Art.cue, size: CGSize(width: 14, height: 12))
            cue.position = CGPoint(x: 0, y: barY + 12)
            cue.zPosition = 4
            addChild(cue)
        }
        barFill.zPosition = 3
        addChild(barBack)
        addChild(barFill)

        alpha = 0
        setScale(0.6)
        run(.group([.fadeIn(withDuration: 0.3), .scale(to: 1, duration: 0.3)]))
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) n'est pas utilisé")
    }

    func sync(_ enemy: Enemy, cellSize: CGFloat) {
        position = CGPoint(x: enemy.pos.x * cellSize, y: enemy.pos.y * cellSize)
        if kind == .ram || kind == .sapper { body.zRotation = enemy.heading }
        body.colorBlendFactor = enemy.flash > 0 ? 0.8 : 0
        body.blendMode = enemy.flash > 0 ? .add : .alpha
        let ratio = CGFloat(max(enemy.hp, 0)) / CGFloat(max(enemy.maxHP, 1))
        barFill.xScale = ratio
        let damaged = enemy.hp < enemy.maxHP
        barBack.isHidden = !damaged
        barFill.isHidden = !damaged
    }
}

final class CannonNode: SKNode {
    let barrel = SKSpriteNode(texture: Art.cannonBarrel)
    private let base = SKSpriteNode(texture: Art.cannonBase)
    private let light = SKSpriteNode(texture: Art.glow, size: CGSize(width: 22, height: 22))
    private let marker = SKSpriteNode(texture: Art.ring, size: CGSize(width: 50, height: 50))

    override init() {
        super.init()
        marker.colorBlendFactor = 1
        marker.zPosition = -1
        marker.isHidden = true
        marker.run(.repeatForever(.sequence([.scale(to: 1.12, duration: 0.6), .scale(to: 0.94, duration: 0.6)])))
        addChild(marker)
        let shadow = SKSpriteNode(texture: Art.glow, size: CGSize(width: 54, height: 40))
        shadow.color = .black
        shadow.colorBlendFactor = 1
        shadow.alpha = 0.4
        shadow.position = CGPoint(x: 4, y: -7)
        shadow.zPosition = -0.5
        addChild(shadow)
        addChild(base)
        barrel.anchorPoint = CGPoint(x: 0.22, y: 0.5)
        barrel.zPosition = 1
        addChild(barrel)
        light.color = UIColor(hex: 0x2ED3C6)
        light.colorBlendFactor = 1
        light.blendMode = .add
        light.zPosition = 2
        addChild(light)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) n'est pas utilisé")
    }

    /// `enclosed` : le canon est actuellement entouré de murs. `building` : phase de construction.
    func sync(_ cannon: Cannon, aimAngle: CGFloat?, enclosed: Bool, building: Bool) {
        barrel.zRotation = aimAngle ?? cannon.angle
        if cannon.outpost {
            // En construction, l'anneau dit si le canon avancé sera armé au prochain siège.
            let ready = building ? enclosed : cannon.armed
            marker.isHidden = !building
            marker.color = UIColor(hex: enclosed ? 0x2ED3C6 : 0xFFD772)
            alpha = ready ? 1 : 0.5
        }
        light.alpha = cannon.isUsable && cannon.cooldown <= 0 ? 0.9 : 0.1
        let dead = !cannon.isAlive
        base.color = .black
        barrel.color = .black
        base.colorBlendFactor = dead ? 0.65 : 0
        barrel.colorBlendFactor = dead ? 0.65 : 0
    }

    func recoil() {
        let angle = barrel.zRotation
        let back = SKAction.moveBy(x: -cos(angle) * 6, y: -sin(angle) * 6, duration: 0.05)
        barrel.run(.sequence([back, back.reversed()]))
    }
}

final class ProjectileNode: SKNode {
    let body = SKNode()
    private let shadow = SKSpriteNode(texture: Art.glow, size: CGSize(width: 18, height: 10))

    init(kind: ProjectileKind) {
        super.init()
        shadow.color = .black
        shadow.colorBlendFactor = 1
        shadow.alpha = 0.3
        addChild(shadow)

        let halo = SKSpriteNode(texture: Art.glow, size: CGSize(width: 30, height: 30))
        halo.color = ProjectileNode.color(kind)
        halo.colorBlendFactor = 1
        halo.blendMode = .add
        let core = SKSpriteNode(texture: Art.glow, size: CGSize(width: kind == .boulder ? 16 : 11, height: kind == .boulder ? 16 : 11))
        core.color = kind == .boulder ? UIColor(hex: 0x5A2A22) : .white
        core.colorBlendFactor = 1
        body.addChild(halo)
        body.addChild(core)
        if kind == .fragment { body.setScale(0.7) }
        if !kind.isPlayer && (ProgressStore.shared.data.settings.colorCues ?? false) {
            // Repère de forme : les tirs ennemis portent un anneau, pas ceux du joueur.
            let ring = SKSpriteNode(texture: Art.ring, size: CGSize(width: 26, height: 26))
            ring.color = .white
            ring.colorBlendFactor = 1
            body.addChild(ring)
        }
        addChild(body)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) n'est pas utilisé")
    }

    static func color(_ kind: ProjectileKind) -> UIColor {
        switch kind {
        case .shell: return UIColor(hex: 0xFFD772)
        case .fragment: return UIColor(hex: 0x2ED3C6)
        case .boulder: return UIColor(hex: 0xFF6B5E)
        case .bolt: return UIColor(hex: 0xFF9A8F)
        case .bomb: return UIColor(hex: 0xC4A5FF)
        }
    }

    /// Le projectile suit le sol en ligne droite ; sa hauteur décale le corps vers le haut
    /// et le grossit légèrement, ce qui donne l'illusion d'une cloche vue de dessus.
    func sync(_ p: Projectile, cellSize: CGFloat) {
        let t = CGFloat(p.progress)
        let ground = CGPoint(x: (p.from.x + (p.to.x - p.from.x) * t) * cellSize,
                             y: (p.from.y + (p.to.y - p.from.y) * t) * cellSize)
        let height = CGFloat(p.arc) * 4 * t * (1 - t)
        position = ground
        body.position = CGPoint(x: 0, y: height * cellSize * 0.55)
        let base: CGFloat = p.kind == .fragment ? 0.7 : 1
        body.setScale(base * (1 + height * 0.12))
        shadow.alpha = 0.3 / (1 + height * 0.4)
    }
}
