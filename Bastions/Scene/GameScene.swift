import SpriteKit
import UIKit

/// Dessine la partie et relaie les touchers. Toute la logique vit dans `GameSession`.
final class GameScene: SKScene {
    let session: GameSession

    /// Marges réservées à l'interface SwiftUI, fournies par l'écran de jeu.
    var insets = UIEdgeInsets.zero {
        didSet { if insets != oldValue { layoutBoard() } }
    }

    let cs = Board.cellSize
    private let backdrop: Backdrop
    private let board = SKNode()
    let world = SKNode()
    private let territoryLayer = SKNode()
    private let wallLayer = SKNode()
    private let groundLayer = SKNode()
    let fxLayer = SKNode()
    private let airLayer = SKNode()
    private let overlayLayer = SKNode()

    private var wallNodes: [Cell: SKSpriteNode] = [:]
    private var seenWallsVersion = -1
    // Château ennemi
    private let castleLayer = SKNode()
    private let castleGround = SKNode()
    private var enemyWallNodes: [Cell: SKSpriteNode] = [:]
    private var seenEnemyWallsVersion = -1
    private var seenCastleSerial = -1
    let keepNode = SKSpriteNode(texture: Art.disc, size: CGSize(width: 66, height: 66))
    private let keepShadow = SKSpriteNode(texture: Art.glow, size: CGSize(width: 80, height: 56))
    private let keepWard = SKSpriteNode(texture: Art.ring, size: CGSize(width: 92, height: 92))
    private let keepBarBack = SKSpriteNode(color: UIColor(hex: 0x0B1030, alpha: 0.8), size: CGSize(width: 62, height: 7))
    private let keepBarFill = SKSpriteNode(color: UIColor(hex: 0xFF6B5E), size: CGSize(width: 60, height: 5))
    private(set) var cannonNodes: [Int: CannonNode] = [:]
    private(set) var enemyNodes: [Int: EnemyNode] = [:]
    private(set) var projectileNodes: [Int: ProjectileNode] = [:]
    /// Les créatures et leurs gags (pure mise en scène).
    private(set) var gags: Gags!
    private var ghostNodes: [SKSpriteNode] = []
    private var previewDots: [SKSpriteNode] = []
    private let impactRing = SKSpriteNode(texture: Art.ring, size: CGSize(width: 44, height: 44))
    private let reticle = SKSpriteNode(texture: Art.ring, size: CGSize(width: 16, height: 16))
    private let selectionRing = SKSpriteNode(texture: Art.ring, size: CGSize(width: 56, height: 56))
    private let enemyRing = SKSpriteNode(texture: Art.ring, size: CGSize(width: 62, height: 62))
    private let crystalNode = SKSpriteNode(texture: Art.crystal)
    private let crystalGlow = SKSpriteNode(texture: Art.glow, size: CGSize(width: 130, height: 130))
    private let shieldNode = SKSpriteNode(texture: Art.glow, size: CGSize(width: 150, height: 150))
    private let shieldRing = SKSpriteNode(texture: Art.ring, size: CGSize(width: 120, height: 120))

    private var lastTime: TimeInterval = 0
    private var frameCount = 0
    private var ghostAnchor: Cell?
    private var touchPickedCannon = false
    private var touchStart = CGPoint.zero
    private var dragging = false
    private let input = ControllerInput()
    private let cursorNode = SKSpriteNode(texture: Art.ring, size: CGSize(width: 34, height: 34))

    var reduceEffects: Bool { session.store.data.settings.reduceEffects }

    init(session: GameSession) {
        self.session = session
        backdrop = Backdrop(theme: session.level.theme, reduce: session.store.data.settings.reduceEffects)
        super.init(size: CGSize(width: 844, height: 390))
        scaleMode = .resizeFill
        backgroundColor = UIColor(hex: session.level.theme.top)

        addChild(backdrop)
        addChild(board)
        board.addChild(world)
        world.addChild(castleLayer)
        castleLayer.addChild(castleGround)
        let layers: [(SKNode, CGFloat)] = [(territoryLayer, 6), (wallLayer, 10), (groundLayer, 12),
                                           (fxLayer, 20), (airLayer, 30), (overlayLayer, 40)]
        for (layer, z) in layers {
            layer.zPosition = z
            world.addChild(layer)
        }
        buildIsland()
        buildFixtures()
        gags = Gags(scene: self)
        gags.setUp()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) n'est pas utilisé")
    }

    func point(_ p: CGPoint) -> CGPoint {
        CGPoint(x: p.x * cs, y: p.y * cs)
    }

    // MARK: Mise en page

    override func didMove(to view: SKView) {
        view.isMultipleTouchEnabled = false
        backdrop.rebuild(size: size)
        layoutBoard()
    }

    override func didChangeSize(_ oldSize: CGSize) {
        backdrop.rebuild(size: size)
        layoutBoard()
    }

    private func layoutBoard() {
        let width = size.width - insets.left - insets.right
        let height = size.height - insets.top - insets.bottom
        guard width > 0, height > 0 else { return }
        let boardWidth = CGFloat(Board.cols) * cs
        let boardHeight = CGFloat(Board.rows) * cs
        let scale = min(width / boardWidth, height / boardHeight)
        board.setScale(scale)
        board.position = CGPoint(
            x: insets.left + (width - boardWidth * scale) / 2,
            y: insets.bottom + (height - boardHeight * scale) / 2
        )
    }

    // MARK: Décor fixe

    private func shape(_ path: CGPath, _ color: UIColor, z: CGFloat) -> SKShapeNode {
        let node = SKShapeNode(path: path)
        node.fillColor = color
        node.strokeColor = .clear
        node.lineWidth = 0
        node.zPosition = z
        return node
    }

    private func buildIsland() {
        let theme = session.level.theme
        let land = session.land
        var rng = SeededRNG(seed: session.level.seed &+ 99)
        let cliffColor = UIColor(hex: theme.cliff)

        let ground = SKSpriteNode(texture: Art.island(land: land, theme: theme, seed: session.level.seed))
        ground.anchorPoint = .zero
        ground.size = Art.islandCanvas(columns: Board.maxLandColumn + 1)
        ground.position = CGPoint(x: -Art.islandMargin, y: -Art.islandDepth)
        ground.zPosition = 3
        world.addChild(ground)

        for cell in land {
            let tile = SKSpriteNode(texture: Art.tile, size: CGSize(width: cs, height: cs))
            tile.position = point(cell.center)
            tile.alpha = (cell.c + cell.r) % 2 == 0 ? 0.13 : 0.05
            tile.zPosition = 4
            world.addChild(tile)
        }
    }

    // MARK: Château ennemi

    /// Reconstruit l'île et le donjon d'en face quand un nouveau château se présente.
    private func syncCastle() {
        let castle = session.castle
        if seenCastleSerial != session.castleSerial {
            let first = seenCastleSerial < 0
            seenCastleSerial = session.castleSerial
            seenEnemyWallsVersion = -1
            castleGround.removeAllChildren()
            let columns = Board.cols - EnemyCastle.firstColumn
            let ground = SKSpriteNode(texture: Art.island(land: castle.land, theme: session.level.theme,
                                                          seed: castle.spec.seed, origin: EnemyCastle.firstColumn,
                                                          columns: columns, shade: 0.3))
            ground.anchorPoint = .zero
            ground.size = Art.islandCanvas(columns: columns)
            ground.position = CGPoint(x: CGFloat(EnemyCastle.firstColumn) * cs - Art.islandMargin, y: -Art.islandDepth)
            ground.zPosition = 3
            castleGround.addChild(ground)
            for cell in castle.land {
                let tile = SKSpriteNode(texture: Art.tile, size: CGSize(width: cs, height: cs))
                tile.position = point(cell.center)
                tile.color = UIColor(hex: 0xFF6B5E)
                tile.colorBlendFactor = 0.6
                tile.alpha = (cell.c + cell.r) % 2 == 0 ? 0.12 : 0.05
                tile.zPosition = 4
                castleGround.addChild(tile)
            }
            keepNode.texture = Art.keep(castle.style)
            keepNode.position = point(castle.keep.center)
            keepNode.removeAllActions()
            keepNode.setScale(1)
            // Dans une enceinte d'une seule case, le donjon se fait plus petit pour ne pas
            // mordre sur ses propres murs.
            let side: CGFloat = castle.interior.count == 1 ? 46 : 64
            keepNode.size = CGSize(width: side, height: side)
            keepWard.size = CGSize(width: side + 26, height: side + 26)
            keepNode.alpha = 1
            keepNode.colorBlendFactor = 0
            keepShadow.position = keepNode.position + CGPoint(x: 5, y: -9)
            keepShadow.size = CGSize(width: side * 1.35, height: side * 0.95)
            keepWard.position = keepNode.position
            keepBarBack.position = keepNode.position + CGPoint(x: 0, y: side / 2 + 12)
            keepBarFill.position = keepNode.position + CGPoint(x: -30, y: side / 2 + 12)
            if !first {
                // Les châteaux flottent : le suivant arrive par le large.
                castleLayer.position = CGPoint(x: cs * 8, y: 0)
                let arrive = SKAction.move(to: .zero, duration: 0.9)
                arrive.timingMode = .easeOut
                castleLayer.run(arrive)
            }
        }
        if seenEnemyWallsVersion != session.enemyWallsVersion {
            seenEnemyWallsVersion = session.enemyWallsVersion
            let maxHP = max(session.level.castleWallHP, 1)
            for cell in Array(enemyWallNodes.keys) where session.enemyWalls[cell] == nil {
                enemyWallNodes[cell]?.removeFromParent()
                enemyWallNodes[cell] = nil
            }
            for (cell, hp) in session.enemyWalls {
                let ratio = Double(hp) / Double(maxHP)
                let texture = Art.enemyWall(damage: ratio >= 0.99 ? 0 : (ratio > 0.5 ? 1 : 2), style: castle.style)
                if let node = enemyWallNodes[cell] {
                    node.texture = texture
                } else {
                    let node = SKSpriteNode(texture: texture, size: Art.wallCanvas)
                    node.anchorPoint = Art.wallAnchor
                    node.position = point(cell.center)
                    node.color = .white
                    node.zPosition = 10 + CGFloat(Board.rows - cell.r) * 0.01
                    castleLayer.addChild(node)
                    enemyWallNodes[cell] = node
                }
            }
        }
        let standing = session.keepHP > 0
        keepShadow.isHidden = !standing
        if !standing, keepNode.alpha == 1, !keepNode.hasActions() { keepNode.alpha = 0.001 }
        let ratio = CGFloat(session.keepHP) / CGFloat(max(session.keepMaxHP, 1))
        keepBarFill.xScale = ratio
        let showBar = standing && session.keepHP < session.keepMaxHP
        keepBarBack.isHidden = !showBar
        keepBarFill.isHidden = !showBar
        // Halo de protection : enceinte intacte (rouge) ou Colosse gardien (or).
        let warded = standing && (session.castleEnclosed || session.keepGuarded)
        keepWard.color = UIColor(hex: session.keepGuarded ? 0xFFD772 : 0xFF6B5E)
        keepWard.alpha += ((warded ? 0.75 : 0) - keepWard.alpha) * 0.15
    }

    private func buildFixtures() {
        let crystalPoint = point(session.level.crystal.center)

        crystalGlow.position = crystalPoint
        crystalGlow.color = UIColor(hex: 0x2ED3C6)
        crystalGlow.colorBlendFactor = 1
        crystalGlow.blendMode = .add
        crystalGlow.alpha = 0.55
        crystalGlow.zPosition = 1
        let pulse = SKAction.sequence([.scale(to: 1.15, duration: 1.3), .scale(to: 0.95, duration: 1.3)])
        pulse.timingMode = .easeInEaseOut
        crystalGlow.run(.repeatForever(pulse))
        groundLayer.addChild(crystalGlow)

        crystalNode.size = CGSize(width: 36, height: 48)
        crystalNode.position = crystalPoint + CGPoint(x: 0, y: 6)
        crystalNode.zPosition = 5
        crystalNode.color = .white
        let float = SKAction.sequence([.moveBy(x: 0, y: 4, duration: 1.4), .moveBy(x: 0, y: -4, duration: 1.4)])
        float.timingMode = .easeInEaseOut
        crystalNode.run(.repeatForever(float))
        groundLayer.addChild(crystalNode)

        shieldNode.position = crystalPoint
        shieldNode.color = UIColor(hex: 0x7FE9FF)
        shieldNode.colorBlendFactor = 1
        shieldNode.blendMode = .add
        shieldNode.alpha = 0
        shieldNode.zPosition = 6
        groundLayer.addChild(shieldNode)
        shieldRing.position = crystalPoint
        shieldRing.color = UIColor(hex: 0x7FE9FF)
        shieldRing.colorBlendFactor = 1
        shieldRing.alpha = 0
        shieldRing.zPosition = 7
        shieldRing.run(.repeatForever(.rotate(byAngle: .pi, duration: 6)))
        groundLayer.addChild(shieldRing)

        keepShadow.color = .black
        keepShadow.colorBlendFactor = 1
        keepShadow.alpha = 0.45
        keepShadow.zPosition = 11.5
        castleLayer.addChild(keepShadow)
        keepNode.zPosition = 12
        castleLayer.addChild(keepNode)
        keepWard.colorBlendFactor = 1
        keepWard.alpha = 0
        keepWard.zPosition = 13
        keepWard.run(.repeatForever(.rotate(byAngle: -.pi, duration: 8)))
        castleLayer.addChild(keepWard)
        keepBarBack.zPosition = 14
        keepBarFill.zPosition = 15
        keepBarFill.anchorPoint = CGPoint(x: 0, y: 0.5)
        castleLayer.addChild(keepBarBack)
        castleLayer.addChild(keepBarFill)

        for cannon in session.cannons {
            let node = CannonNode()
            node.position = point(cannon.cell.center)
            node.zPosition = 4
            groundLayer.addChild(node)
            cannonNodes[cannon.id] = node
        }

        selectionRing.color = UIColor(hex: 0x2ED3C6)
        selectionRing.colorBlendFactor = 1
        selectionRing.zPosition = 3
        selectionRing.isHidden = true
        let breathe = SKAction.sequence([.scale(to: 1.12, duration: 0.5), .scale(to: 0.95, duration: 0.5)])
        selectionRing.run(.repeatForever(breathe))
        groundLayer.addChild(selectionRing)

        impactRing.color = UIColor(hex: 0xFFD772)
        impactRing.colorBlendFactor = 1
        impactRing.isHidden = true
        impactRing.run(.repeatForever(.sequence([.scale(to: 1.15, duration: 0.4), .scale(to: 0.9, duration: 0.4)])))
        overlayLayer.addChild(impactRing)

        reticle.color = .white
        reticle.colorBlendFactor = 1
        reticle.alpha = 0.7
        reticle.isHidden = true
        overlayLayer.addChild(reticle)

        enemyRing.color = UIColor(hex: 0xFFD772)
        enemyRing.colorBlendFactor = 1
        enemyRing.isHidden = true
        enemyRing.run(.repeatForever(.rotate(byAngle: -.pi, duration: 3)))
        overlayLayer.addChild(enemyRing)

        cursorNode.color = .white
        cursorNode.colorBlendFactor = 1
        cursorNode.isHidden = true
        cursorNode.run(.repeatForever(.rotate(byAngle: .pi, duration: 4)))
        overlayLayer.addChild(cursorNode)

        for i in 0..<16 {
            let dot = SKSpriteNode(texture: Art.glow, size: CGSize(width: 12, height: 12))
            dot.color = i % 2 == 0 ? UIColor(hex: 0xFFD772) : .white
            dot.colorBlendFactor = 1
            dot.isHidden = true
            overlayLayer.addChild(dot)
            previewDots.append(dot)
        }
        for _ in 0..<5 {
            let ghost = SKSpriteNode(texture: Art.tile, size: CGSize(width: cs, height: cs))
            ghost.colorBlendFactor = 1
            ghost.alpha = 0.7
            ghost.isHidden = true
            overlayLayer.addChild(ghost)
            ghostNodes.append(ghost)
        }
    }

    // MARK: Boucle

    override func update(_ currentTime: TimeInterval) {
        let dt = lastTime == 0 ? 0 : min(currentTime - lastTime, 0.05)
        lastTime = currentTime
        frameCount += 1

        session.update(dt)
        handleController(dt)
        syncCastle()
        syncWalls()
        syncCannons()
        syncEnemies()
        syncProjectiles()
        syncOverlay()
        syncCrystal()

        for event in session.takeEvents() {
            play(event)
        }
        gags.endFrame(dt)
    }

    private func syncWalls() {
        guard seenWallsVersion != session.wallsVersion else { return }
        seenWallsVersion = session.wallsVersion
        let maxHP = session.upgrades.wallMaxHP
        let tier = min(session.upgrades[.reinforcedWall], 2)
        let style = session.level.playerStyle

        for cell in Array(wallNodes.keys) where session.walls[cell] == nil {
            wallNodes[cell]?.removeFromParent()
            wallNodes[cell] = nil
        }
        for (cell, hp) in session.walls {
            let ratio = Double(hp) / Double(maxHP)
            let damage = ratio >= 0.99 ? 0 : (ratio > 0.5 ? 1 : 2)
            let texture = Art.wall(damage: damage, tier: tier, style: style)
            if let node = wallNodes[cell] {
                node.texture = texture
            } else {
                let node = SKSpriteNode(texture: texture, size: Art.wallCanvas)
                node.anchorPoint = Art.wallAnchor
                node.position = point(cell.center)
                node.color = UIColor(hex: 0xFF6B5E)
                // Les rangées du bas passent devant celles du haut.
                node.zPosition = CGFloat(Board.rows - cell.r) * 0.01
                wallLayer.addChild(node)
                wallNodes[cell] = node
            }
        }

        territoryLayer.removeAllChildren()
        for cell in session.territory {
            let tile = SKSpriteNode(texture: Art.tile, size: CGSize(width: cs, height: cs))
            tile.position = point(cell.center)
            tile.color = UIColor(hex: 0xFFE08A)
            tile.colorBlendFactor = 1
            tile.alpha = 0.3
            territoryLayer.addChild(tile)
        }
    }

    private func syncCannons() {
        let shot = session.phase == .siege ? session.currentBallistics() : nil
        for cannon in session.cannons {
            guard let node = cannonNodes[cannon.id] else { continue }
            var aim: CGFloat?
            if let shot, cannon.id == session.selectedCannon, cannon.isAlive {
                let from = cannon.cell.center
                aim = atan2(shot.impact.y - from.y, shot.impact.x - from.x)
            }
            node.sync(cannon, aimAngle: aim, enclosed: session.territory.contains(cannon.cell),
                      building: session.isBuilding)
        }
        if session.phase == .siege, let id = session.selectedCannon, let node = cannonNodes[id] {
            selectionRing.isHidden = false
            selectionRing.position = node.position
        } else {
            selectionRing.isHidden = true
        }
    }

    private func syncEnemies() {
        var alive = Set<Int>()
        for enemy in session.enemies {
            alive.insert(enemy.id)
            let node: EnemyNode
            if let existing = enemyNodes[enemy.id] {
                node = existing
            } else {
                node = EnemyNode(enemy: enemy)
                (enemy.kind == .airship ? airLayer : groundLayer).addChild(node)
                enemyNodes[enemy.id] = node
            }
            node.sync(enemy, cellSize: cs)
        }
        for id in Array(enemyNodes.keys) where !alive.contains(id) {
            let node = enemyNodes.removeValue(forKey: id)
            if let node { gags.orphanCrews(node.detachCrew(into: gags.layer)) }
            node?.run(.sequence([.group([.fadeOut(withDuration: 0.25), .scale(to: 0.7, duration: 0.25)]), .removeFromParent()]))
        }
    }

    private func syncProjectiles() {
        var alive = Set<Int>()
        for projectile in session.projectiles {
            alive.insert(projectile.id)
            let node: ProjectileNode
            if let existing = projectileNodes[projectile.id] {
                node = existing
            } else {
                node = ProjectileNode(kind: projectile.kind)
                airLayer.addChild(node)
                projectileNodes[projectile.id] = node
            }
            node.sync(projectile, cellSize: cs)
            if !reduceEffects && frameCount % 2 == 0 {
                let trail = SKSpriteNode(texture: Art.glow, size: CGSize(width: 12, height: 12))
                trail.color = ProjectileNode.color(projectile.kind)
                trail.colorBlendFactor = 1
                trail.blendMode = .add
                trail.alpha = 0.6
                trail.position = node.position + node.body.position
                fxLayer.addChild(trail)
                trail.run(.sequence([.group([.fadeOut(withDuration: 0.3), .scale(to: 0.2, duration: 0.3)]), .removeFromParent()]))
            }
        }
        for id in Array(projectileNodes.keys) where !alive.contains(id) {
            projectileNodes.removeValue(forKey: id)?.removeFromParent()
        }
    }

    private func syncOverlay() {
        // Fantôme de la pièce pendant la construction.
        var ghostCells: [Cell] = []
        var ghostColor = UIColor(hex: 0x2ED3C6)
        if session.isBuilding, let anchor = ghostAnchor {
            if session.tool == .hammer {
                ghostCells = [anchor]
                let repairable = (session.walls[anchor] ?? Int.max) < session.upgrades.wallMaxHP
                ghostColor = UIColor(hex: repairable ? 0xFFD772 : 0xFF6B5E)
            } else {
                let spot = session.footprint(at: anchor)
                ghostCells = spot.cells
                ghostColor = UIColor(hex: spot.valid ? 0x2ED3C6 : 0xFF6B5E)
            }
        }
        for (i, ghost) in ghostNodes.enumerated() {
            if i < ghostCells.count {
                ghost.isHidden = false
                ghost.position = point(ghostCells[i].center)
                ghost.color = ghostColor
            } else {
                ghost.isHidden = true
            }
        }

        // Trajectoire prévisionnelle du tir du joueur.
        guard session.phase == .siege, let shot = session.currentBallistics(),
              let id = session.selectedCannon, let cannon = session.cannons.first(where: { $0.id == id }) else {
            previewDots.forEach { $0.isHidden = true }
            impactRing.isHidden = true
            reticle.isHidden = true
            enemyRing.isHidden = true
            return
        }
        let from = cannon.cell.center
        for (i, dot) in previewDots.enumerated() {
            let t = CGFloat(i + 1) / CGFloat(previewDots.count + 1)
            let ground = from + (shot.impact - from) * t
            let height = CGFloat(shot.arc) * 4 * t * (1 - t)
            dot.isHidden = false
            dot.position = point(ground) + CGPoint(x: 0, y: height * cs * 0.55)
            dot.alpha = cannon.cooldown <= 0 ? 0.95 : 0.4
        }
        impactRing.isHidden = false
        impactRing.position = point(shot.impact)
        reticle.isHidden = shot.aim.distance(to: shot.impact) < 0.25
        reticle.position = point(shot.aim)

        let reach = session.upgrades.blastRadius
        if let hit = session.enemies.first(where: { Double($0.pos.distance(to: shot.impact)) <= reach + $0.kind.radius }) {
            enemyRing.isHidden = false
            enemyRing.position = point(hit.pos)
        } else if session.keepHP > 0, session.enemyWalls[Cell.containing(shot.impact)] != nil {
            // Le tir prévu touchera un mur du château ennemi.
            enemyRing.isHidden = false
            enemyRing.position = point(Cell.containing(shot.impact).center)
        } else if session.keepHP > 0, Double(shot.impact.distance(to: session.castle.keep.center)) <= reach + 0.6 {
            enemyRing.isHidden = false
            enemyRing.position = point(session.castle.keep.center)
        } else {
            enemyRing.isHidden = true
        }
    }

    private func syncCrystal() {
        let health = CGFloat(session.crystalHP) / CGFloat(GameSession.crystalMaxHP)
        crystalGlow.alpha = 0.2 + 0.4 * health
        crystalGlow.color = UIColor(hex: health > 0.35 ? 0x2ED3C6 : 0xFF6B5E)
        let shield: CGFloat = session.shieldActive ? 1 : 0
        shieldNode.alpha += (shield * 0.45 - shieldNode.alpha) * 0.15
        shieldRing.alpha += (shield * 0.9 - shieldRing.alpha) * 0.15
    }

    // MARK: Manette et clavier

    private func handleController(_ dt: Double) {
        let actions = input.poll(dt)
        if !actions.isEmpty { gags.touched() }
        cursorNode.isHidden = !input.isActive
        guard input.isActive else { return }
        cursorNode.position = point(input.cursor)
        let cell = Cell.containing(input.cursor)

        if actions.contains(.pause), session.result == nil {
            session.paused.toggle()
        }
        guard !session.paused || session.mode.isMultiplayer else { return }

        if session.isBuilding {
            ghostAnchor = cell
            for action in actions {
                switch action {
                case .confirm:
                    if session.tool == .hammer { session.hammer(at: cell) } else { session.place(at: cell) }
                case .rotate: session.rotate()
                case .undo: session.undo()
                case .toggleTool:
                    if session.phase == .repair, session.repairCharges > 0 {
                        session.tool = session.tool == .hammer ? .piece : .hammer
                    }
                case .finish: session.finishBuilding()
                default: break
                }
            }
        } else if session.phase == .siege {
            if input.moved || !session.hasTarget { session.setTarget(input.cursor) }
            for action in actions {
                switch action {
                case .confirm:
                    session.setTarget(input.cursor)
                    session.publishSiege()
                    session.fire()
                case .nextCannon:
                    let usable = session.cannons.filter { $0.isUsable }
                    if let current = usable.firstIndex(where: { $0.id == session.selectedCannon }) {
                        session.selectCannon(usable[(current + 1) % usable.count].id)
                    } else if let first = usable.first {
                        session.selectCannon(first.id)
                    }
                default: break
                }
            }
        }
    }

    // MARK: Touchers

    private enum TouchStage { case began, moved, ended, cancelled }

    private func handle(_ touches: Set<UITouch>, _ stage: TouchStage) {
        gags.touched()
        guard let touch = touches.first, !session.paused else {
            ghostAnchor = nil
            return
        }
        let location = touch.location(in: world)
        var unit = CGPoint(x: location.x / cs, y: location.y / cs)
        if stage == .began {
            // Dès que le doigt revient, le curseur de la manette s'efface.
            input.deactivate()
            touchStart = unit
            dragging = false
        } else if unit.distance(to: touchStart) > 0.6 {
            dragging = true
        }
        // Un simple toucher pose la pièce sous le doigt. Dès que le doigt glisse, la pièce
        // remonte au-dessus de lui pour rester visible ; le décalage se réduit près du bord
        // inférieur afin que la première rangée reste atteignable.
        if session.isBuilding, dragging, session.tool == .piece {
            unit.y += min(1.6, max(0, unit.y - 0.2))
        }
        let cell = Cell.containing(unit)

        if session.isBuilding {
            guard Board.contains(cell) else {
                ghostAnchor = nil
                return
            }
            switch stage {
            case .began, .moved:
                ghostAnchor = cell
            case .ended:
                ghostAnchor = nil
                if session.tool == .hammer {
                    session.hammer(at: cell)
                } else {
                    session.place(at: cell)
                }
            case .cancelled:
                ghostAnchor = nil
            }
        } else if session.phase == .siege {
            switch stage {
            case .began:
                touchPickedCannon = session.siegeTouch(at: unit, began: true)
            case .moved:
                if !touchPickedCannon { session.siegeTouch(at: unit, began: false) }
            default:
                break
            }
        }
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) { handle(touches, .began) }
    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) { handle(touches, .moved) }
    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) { handle(touches, .ended) }
    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) { handle(touches, .cancelled) }

    // MARK: Événements → effets

    private func play(_ event: GameEvent) {
        gags.handle(event)
        switch event {
        case .wallsPlaced(let cells):
            for cell in cells {
                guard let node = wallNodes[cell] else { continue }
                node.setScale(0.4)
                node.run(.sequence([.scale(to: 1.15, duration: 0.1), .scale(to: 1, duration: 0.08)]))
                burst(at: point(cell.center), color: UIColor(hex: 0xDCE4F5), count: 4, reach: 26, smoke: false)
            }
        case .wallHit(let cell):
            if let node = wallNodes[cell] {
                node.run(.sequence([.colorize(withColorBlendFactor: 0.7, duration: 0.05), .colorize(withColorBlendFactor: 0, duration: 0.25)]))
            }
        case .wallDestroyed(let cell):
            debris(at: point(cell.center))
            shake(4)
        case .wallRepaired(let cell):
            burst(at: point(cell.center), color: UIColor(hex: 0xFFD772), count: 8, reach: 30, smoke: false)
            wallNodes[cell]?.run(.sequence([.scale(to: 1.18, duration: 0.08), .scale(to: 1, duration: 0.1)]))
        case .invalid(let cells):
            for cell in cells where Board.contains(cell) {
                let tile = SKSpriteNode(texture: Art.tile, size: CGSize(width: cs, height: cs))
                tile.position = point(cell.center)
                tile.color = UIColor(hex: 0xFF6B5E)
                tile.colorBlendFactor = 1
                tile.alpha = 0.8
                fxLayer.addChild(tile)
                tile.run(.sequence([.fadeOut(withDuration: 0.3), .removeFromParent()]))
            }
        case .cannonFired(let id):
            guard let node = cannonNodes[id] else { return }
            node.recoil()
            let angle = node.barrel.zRotation
            let muzzle = node.position + CGPoint(x: cos(angle) * 30, y: sin(angle) * 30)
            flash(at: muzzle, color: UIColor(hex: 0xFFD772), size: 60)
            burst(at: muzzle, color: UIColor(hex: 0xFFD772), count: 5, reach: 30, smoke: true)
        case .cannonHit(let id):
            if let node = cannonNodes[id] {
                flash(at: node.position, color: UIColor(hex: 0xFF6B5E), size: 70)
            }
        case .explosion(let p, let style):
            let at = point(p)
            switch style {
            case .playerHit:
                flash(at: at, color: UIColor(hex: 0xFFD772), size: 110)
                burst(at: at, color: UIColor(hex: 0xFFD772), count: 12, reach: 60, smoke: true)
                ringPulse(at: at, color: UIColor(hex: 0xFFD772), size: 90)
            case .playerMiss:
                flash(at: at, color: UIColor(hex: 0xDCE4F5), size: 60)
                burst(at: at, color: UIColor(hex: 0xDCE4F5), count: 6, reach: 36, smoke: true)
            case .enemyHit:
                flash(at: at, color: UIColor(hex: 0xFF6B5E), size: 100)
                burst(at: at, color: UIColor(hex: 0xFF9A8F), count: 10, reach: 52, smoke: true)
            case .dust:
                burst(at: at, color: UIColor(hex: 0xC9B8A8), count: 4, reach: 24, smoke: true)
            }
        case .enemyDestroyed(let p, _):
            let at = point(p)
            flash(at: at, color: UIColor(hex: 0xFFB36B), size: 170)
            burst(at: at, color: UIColor(hex: 0xFF6B5E), count: 16, reach: 90, smoke: true)
            burst(at: at, color: UIColor(hex: 0xFFD772), count: 10, reach: 60, smoke: false)
            ringPulse(at: at, color: UIColor(hex: 0xFFD772), size: 150)
            shake(5)
        case .enemiesRetreat:
            break
        case .crystalHit:
            crystalNode.run(.sequence([.colorize(with: UIColor(hex: 0xFF6B5E), colorBlendFactor: 0.9, duration: 0.05),
                                       .colorize(withColorBlendFactor: 0, duration: 0.4)]))
            ringPulse(at: crystalGlow.position, color: UIColor(hex: 0xFF6B5E), size: 170)
            shake(9)
        case .shieldHit:
            ringPulse(at: crystalGlow.position, color: UIColor(hex: 0x7FE9FF), size: 170)
        case .text(let string, let p, let tone):
            floatingText(string, at: point(p), tone: tone)
        case .enemyWallHit(let cell):
            enemyWallNodes[cell]?.run(.sequence([.colorize(with: .white, colorBlendFactor: 0.8, duration: 0.05),
                                                 .colorize(withColorBlendFactor: 0, duration: 0.25)]))
        case .enemyWallDestroyed(let cell):
            debris(at: point(cell.center))
            shake(3)
        case .enemyWallRepaired(let cell):
            burst(at: point(cell.center), color: UIColor(hex: 0xFF9A8F), count: 8, reach: 30, smoke: false)
        case .keepHit:
            keepNode.color = .white
            keepNode.run(.sequence([.colorize(withColorBlendFactor: 0.8, duration: 0.05),
                                    .colorize(withColorBlendFactor: 0, duration: 0.3)]))
            ringPulse(at: keepNode.position, color: UIColor(hex: 0xFFD772), size: 130)
            shake(4)
        case .keepShield:
            ringPulse(at: keepNode.position, color: UIColor(hex: session.keepGuarded ? 0xFFD772 : 0xFF6B5E), size: 150)
        case .keepDestroyed:
            let at = keepNode.position
            flash(at: at, color: UIColor(hex: 0xFFB36B), size: 260)
            burst(at: at, color: UIColor(hex: 0xFF6B5E), count: 26, reach: 130, smoke: true)
            burst(at: at, color: UIColor(hex: 0xFFD772), count: 18, reach: 90, smoke: false)
            ringPulse(at: at, color: UIColor(hex: 0xFFD772), size: 240)
            for _ in 0..<4 { debris(at: at + CGPoint(x: CGFloat.random(in: -20...20), y: CGFloat.random(in: -20...20))) }
            keepNode.run(.group([.fadeAlpha(to: 0.001, duration: 0.5), .scale(to: 0.5, duration: 0.5)]))
            shake(10)
        }
    }

    private func flash(at position: CGPoint, color: UIColor, size: CGFloat) {
        let node = SKSpriteNode(texture: Art.glow, size: CGSize(width: size, height: size))
        node.position = position
        node.color = color
        node.colorBlendFactor = 1
        node.blendMode = .add
        node.setScale(0.3)
        fxLayer.addChild(node)
        node.run(.sequence([.group([.scale(to: 1, duration: 0.12), .fadeOut(withDuration: 0.3)]), .removeFromParent()]))
    }

    private func ringPulse(at position: CGPoint, color: UIColor, size: CGFloat) {
        guard !reduceEffects else { return }
        let node = SKSpriteNode(texture: Art.ring, size: CGSize(width: size, height: size))
        node.position = position
        node.color = color
        node.colorBlendFactor = 1
        node.setScale(0.2)
        fxLayer.addChild(node)
        node.run(.sequence([.group([.scale(to: 1, duration: 0.35), .fadeOut(withDuration: 0.35)]), .removeFromParent()]))
    }

    func burst(at position: CGPoint, color: UIColor, count: Int, reach: CGFloat, smoke: Bool) {
        let sparks = reduceEffects ? max(2, count / 4) : count
        for _ in 0..<sparks {
            let spark = SKSpriteNode(texture: Art.glow, size: CGSize(width: 12, height: 12))
            spark.position = position
            spark.color = color
            spark.colorBlendFactor = 1
            spark.blendMode = .add
            let angle = CGFloat.random(in: 0..<(2 * .pi))
            let distance = CGFloat.random(in: reach * 0.4...reach)
            let duration = Double.random(in: 0.3...0.6)
            let move = SKAction.moveBy(x: cos(angle) * distance, y: sin(angle) * distance, duration: duration)
            move.timingMode = .easeOut
            fxLayer.addChild(spark)
            spark.run(.sequence([.group([move, .fadeOut(withDuration: duration), .scale(to: 0.3, duration: duration)]), .removeFromParent()]))
        }
        guard smoke else { return }
        for _ in 0..<(reduceEffects ? 1 : 3) {
            let puff = SKSpriteNode(texture: Art.glow, size: CGSize(width: 40, height: 40))
            puff.position = position + CGPoint(x: CGFloat.random(in: -8...8), y: CGFloat.random(in: -6...6))
            puff.color = UIColor(hex: 0x3A4058)
            puff.colorBlendFactor = 1
            puff.alpha = 0.4
            puff.setScale(0.5)
            fxLayer.addChild(puff)
            let duration = Double.random(in: 0.7...1.1)
            puff.run(.sequence([.group([.moveBy(x: CGFloat.random(in: -10...10), y: 26, duration: duration),
                                        .scale(to: 1.5, duration: duration), .fadeOut(withDuration: duration)]), .removeFromParent()]))
        }
    }

    private func debris(at position: CGPoint) {
        for _ in 0..<(reduceEffects ? 3 : 9) {
            let side = CGFloat.random(in: 5...10)
            let chunk = SKSpriteNode(color: UIColor(hex: 0xAEB7CC), size: CGSize(width: side, height: side))
            chunk.position = position
            let angle = CGFloat.random(in: 0..<(2 * .pi))
            let distance = CGFloat.random(in: 20...52)
            let duration = Double.random(in: 0.35...0.6)
            fxLayer.addChild(chunk)
            chunk.run(.sequence([.group([.moveBy(x: cos(angle) * distance, y: sin(angle) * distance, duration: duration),
                                         .rotate(byAngle: CGFloat.random(in: -4...4), duration: duration),
                                         .fadeOut(withDuration: duration)]), .removeFromParent()]))
        }
        burst(at: position, color: UIColor(hex: 0xDCE4F5), count: 6, reach: 40, smoke: true)
    }

    private func shake(_ amount: CGFloat) {
        guard !reduceEffects else { return }
        world.removeAction(forKey: "shake")
        var steps: [SKAction] = []
        for i in 0..<5 {
            let fade = amount * CGFloat(5 - i) / 5
            steps.append(.move(to: CGPoint(x: CGFloat.random(in: -fade...fade), y: CGFloat.random(in: -fade...fade)), duration: 0.035))
        }
        steps.append(.move(to: .zero, duration: 0.04))
        world.run(.sequence(steps), withKey: "shake")
    }

    private func floatingText(_ string: String, at position: CGPoint, tone: TextTone) {
        let color: UIColor
        switch tone {
        case .good: color = UIColor(hex: 0xFFE08A)
        case .bad: color = UIColor(hex: 0xFF8A80)
        case .neutral: color = .white
        }
        let descriptor = UIFont.systemFont(ofSize: 19, weight: .heavy).fontDescriptor.withDesign(.rounded)
        let font = UIFont(descriptor: descriptor ?? UIFont.systemFont(ofSize: 19, weight: .heavy).fontDescriptor, size: 19)
        let label = SKLabelNode(attributedText: NSAttributedString(string: string, attributes: [
            .font: font, .foregroundColor: color,
            .strokeColor: UIColor(hex: 0x0B1030), .strokeWidth: -4
        ]))
        label.position = position
        label.zPosition = 50
        label.setScale(0.6)
        overlayLayer.addChild(label)
        label.run(.sequence([
            .group([.scale(to: 1, duration: 0.15), .moveBy(x: 0, y: 34, duration: 1.1),
                    .sequence([.wait(forDuration: 0.7), .fadeOut(withDuration: 0.4)])]),
            .removeFromParent()
        ]))
    }
}
