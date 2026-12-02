import SpriteKit

/// Le metteur en scène des créatures. Il ne lit que les événements déjà rendus par la scène et
/// l'état affiché : il ne touche jamais aux règles. Tout son hasard vient de `random`, jamais du
/// générateur à graine de la partie.
final class Gags {
    private unowned let scene: GameScene
    /// Entre le sol (12) et les effets (20) : les créatures ne cachent ni explosions ni visée.
    let layer = SKNode()

    private var guardians: [CreatureNode] = []
    private var guardianHomes: [CGPoint] = []
    private var gunners: [Int: CreatureNode] = [:]
    private var gunnerBusyUntil: [Int: TimeInterval] = [:]
    /// Équipages qui viennent de quitter leur engin, en attente de l'événement qui dira quoi en faire.
    private var orphans: [CreatureNode] = []
    private var stowaways: [Int: CreatureNode] = [:]
    private var stowawayPositions: [Int: CGPoint] = [:]

    private var idleTime = 0.0
    private var napping = false
    private var snoreTimer = 0.0
    private var wasClosed = false
    private var lastSpoken: [VoiceLine: TimeInterval] = [:]
    private var lastNope: TimeInterval = 0

    init(scene: GameScene) {
        self.scene = scene
        layer.zPosition = 15
        scene.world.addChild(layer)
    }

    private var reduceEffects: Bool { scene.reduceEffects }
    private var session: GameSession { scene.session }
    private var now: TimeInterval { ProcessInfo.processInfo.systemUptime }
    private var cs: CGFloat { Board.cellSize }
    private var rare: Bool { !reduceEffects && Int.random(in: 0..<8) == 0 }

    private func say(_ line: VoiceLine, cooldown: Double = 0.4) {
        if let last = lastSpoken[line], now - last < cooldown { return }
        lastSpoken[line] = now
        Voice.play(line)
    }

    private func spawn(_ faction: Faction, at p: CGPoint, pose: CreaturePose = .stand) -> CreatureNode? {
        guard CreatureCensus.canSpawn(reduceEffects: reduceEffects) else { return nil }
        let node = CreatureNode(faction, pose: pose)
        node.position = p
        layer.addChild(node)
        return node
    }

    /// Point juste hors du plateau, du côté le plus proche.
    private func exit(from p: CGPoint) -> CGPoint {
        let left = p.x < CGFloat(Board.cols) * cs / 2
        return CGPoint(x: left ? -1.5 * cs : (CGFloat(Board.cols) + 1.5) * cs, y: p.y + CGFloat.random(in: -20...20))
    }

    // MARK: Installation

    /// Les deux gardiens du cristal et un canonnier par canon.
    func setUp() {
        let crystal = scene.point(session.level.crystal.center)
        for dx in [-34, 34] as [CGFloat] {
            let home = crystal + CGPoint(x: dx, y: -12)
            let node = CreatureNode(.bricolo)
            node.position = home
            node.face(left: dx > 0)
            node.idle()
            layer.addChild(node)
            guardians.append(node)
            guardianHomes.append(home)
        }
        for cannon in session.cannons {
            let at = scene.point(cannon.cell.center)
            var toward = crystal - at
            let length = max(1, hypot(toward.x, toward.y))
            toward = toward * (26 / length)
            let node = CreatureNode(.bricolo)
            node.position = at + toward
            node.face(left: toward.x < 0)
            node.idle()
            layer.addChild(node)
            gunners[cannon.id] = node
        }
        wasClosed = !session.territory.isEmpty
    }

    // MARK: Ronchons

    func orphanCrews(_ crews: [CreatureNode]) {
        orphans.append(contentsOf: crews)
    }

    private func claimOrphans(near p: CGPoint, within distance: CGFloat) -> [CreatureNode] {
        var claimed: [CreatureNode] = []
        orphans.removeAll { node in
            guard hypot(node.position.x - p.x, node.position.y - p.y) <= distance else { return false }
            claimed.append(node)
            return true
        }
        return claimed
    }

    private func eject(_ crew: [CreatureNode], from at: CGPoint) {
        guard !crew.isEmpty else { return }
        let variant = reduceEffects ? 0 : Int.random(in: 0..<3)
        switch variant {
        case 1: say(.ronchonScream)
        case 2: say(.ronchonWhee)
        default: say(.ronchonOuch)
        }
        for node in crew {
            node.setPose(.panic)
            let side: CGFloat = Bool.random() ? 1 : -1
            switch variant {
            case 1:
                // Parachute-caleçon : il monte, s'ouvre, descend doucement, puis file.
                let top = at + CGPoint(x: side * CGFloat.random(in: 15...35), y: 45)
                node.eject(to: top, height: 25, duration: 0.45, spin: false) { [weak self, weak node] in
                    guard let self, let node else { return }
                    node.setPose(.parachute)
                    let land = top + CGPoint(x: side * 25, y: -70)
                    node.sway(true)
                    node.run(.sequence([.move(to: land, duration: 1.8), .run { [weak node] in
                        node?.sway(false)
                        node?.setPose(.stand)
                    }, .wait(forDuration: 0.3), .run { [weak self, weak node] in
                        guard let self, let node else { return }
                        node.runAway(to: self.exit(from: node.position))
                    }]), withKey: "move")
                }
            case 2:
                // Chute hors de l'île… et rebond sur un nuage.
                let below = CGPoint(x: at.x + side * CGFloat.random(in: 30...70), y: -1.6 * cs)
                node.eject(to: below, height: 60, duration: 0.9, spin: true) { [weak self, weak node] in
                    guard let self, let node else { return }
                    self.scene.burst(at: node.position, color: .white, count: 6, reach: 30, smoke: true)
                    node.hop(height: 18, then: .dizzy) { [weak node] in
                        node?.run(.sequence([.fadeOut(withDuration: 0.3), .removeFromParent()]))
                    }
                }
            default:
                // Vol plané, atterrissage sur la tête, et fuite.
                let landing = at + CGPoint(x: side * CGFloat.random(in: 35...75), y: CGFloat.random(in: -25...25))
                node.eject(to: landing, height: 45, spin: !reduceEffects) { [weak self, weak node] in
                    guard let self, let node else { return }
                    node.setPose(.dizzy)
                    node.run(.sequence([.wait(forDuration: 0.5), .run { [weak self, weak node] in
                        guard let self, let node else { return }
                        node.runAway(to: self.exit(from: node.position))
                    }]), withKey: "move")
                }
            }
        }
    }

    private func retreat() {
        guard !orphans.isEmpty else { return }
        say(.ronchonGrumble)
        for node in orphans {
            node.stopIdle()
            node.setPose(.flag)
            node.run(.sequence([.wait(forDuration: 0.5), .run { [weak self, weak node] in
                guard let self, let node else { return }
                node.runAway(to: self.exit(from: node.position), duration: 1.6, pose: .flag)
            }]), withKey: "move")
        }
        orphans = []
    }

    /// Le donjon ennemi tombe : sa garnison de Ronchons détale, drapeau blanc au vent.
    private func castleFlee() {
        guard scene.keepNode.parent != nil else { return }
        let keep = layer.convert(CGPoint.zero, from: scene.keepNode)
        say(.ronchonScream)
        for i in 0..<(reduceEffects ? 2 : 4) {
            guard let node = spawn(.ronchon, at: keep + CGPoint(x: CGFloat(i - 1) * 12, y: 0), pose: .panic) else { break }
            let landing = keep + CGPoint(x: CGFloat.random(in: -50...50), y: CGFloat.random(in: -40...30))
            node.eject(to: landing, height: 50, spin: !reduceEffects && Bool.random()) { [weak self, weak node] in
                guard let self, let node else { return }
                node.runAway(to: self.exit(from: node.position), duration: 1.6, pose: .flag)
            }
        }
    }

    private func nearestEnemy(to p: CGPoint, within distance: CGFloat, where match: (EnemyNode) -> Bool = { _ in true }) -> EnemyNode? {
        scene.enemyNodes.values
            .filter { match($0) && hypot($0.position.x - p.x, $0.position.y - p.y) <= distance }
            .min { hypot($0.position.x - p.x, $0.position.y - p.y) < hypot($1.position.x - p.x, $1.position.y - p.y) }
    }

    /// Un Ronchon s'accroche au boulet que sa catapulte vient de lancer.
    private func stowaway(from origin: CGPoint) {
        guard let projectile = session.projectiles
            .filter({ $0.kind == .boulder && $0.elapsed < 0.2 && hypot($0.from.x * cs - origin.x, $0.from.y * cs - origin.y) < cs * 0.6 })
            .min(by: { $0.elapsed < $1.elapsed }),
              stowaways[projectile.id] == nil,
              let carrier = scene.projectileNodes[projectile.id],
              CreatureCensus.canSpawn(reduceEffects: reduceEffects) else { return }
        let rider = CreatureNode(.ronchon, pose: .panic)
        rider.setScale(0.7)
        rider.position = CGPoint(x: 0, y: 10)
        carrier.body.addChild(rider)
        stowaways[projectile.id] = rider
        say(.ronchonScream)
    }

    private func updateStowaways() {
        for (id, rider) in stowaways {
            if scene.projectileNodes[id] != nil, rider.parent != nil {
                stowawayPositions[id] = layer.convert(CGPoint.zero, from: rider)
                continue
            }
            stowaways[id] = nil
            let landing = stowawayPositions.removeValue(forKey: id) ?? rider.position
            rider.removeFromParent()
            rider.position = landing
            rider.setScale(0.8)
            layer.addChild(rider)
            rider.setPose(.dizzy)
            rider.hop(height: 14) { [weak self, weak rider] in
                guard let self, let rider else { return }
                rider.runAway(to: self.exit(from: rider.position))
            }
        }
    }

    /// Tous ceux qui voient la scène tournent les yeux vers `p`.
    private func glance(at p: CGPoint, within distance: CGFloat) {
        var watchers = guardians + Array(gunners.values)
        for enemy in scene.enemyNodes.values { watchers += enemy.crew }
        for creature in watchers where creature.parent != nil {
            let me = layer.convert(CGPoint.zero, from: creature)
            if hypot(me.x - p.x, me.y - p.y) <= distance { creature.look(at: p, in: layer) }
        }
    }

    // MARK: Bricolos

    private func guardiansPanic() {
        say(.bricoloScream, cooldown: 1)
        for (node, home) in zip(guardians, guardianHomes) where node.action(forKey: "panic") == nil {
            wake()
            node.stopIdle()
            node.setPose(.panic)
            let start = Double.random(in: 0...(2 * .pi))
            let lap = SKAction.customAction(withDuration: 1.2) { n, elapsed in
                let a = start + Double(elapsed) / 1.2 * 2 * .pi
                n.position = home + CGPoint(x: cos(a) * 18, y: sin(a) * 10)
                (n as? CreatureNode)?.face(left: sin(a) > 0)
            }
            node.run(.sequence([lap, .move(to: home, duration: 0.1), .run { [weak node] in
                node?.setPose(.stand)
                node?.idle()
            }]), withKey: "panic")
        }
    }

    private func guardiansCheer(_ line: VoiceLine) {
        say(line, cooldown: 1)
        for node in guardians where node.action(forKey: "panic") == nil {
            node.dance(times: 2, pose: .cheer)
        }
    }

    private func gunnerFired(_ id: Int) {
        guard let node = gunners[id], now >= gunnerBusyUntil[id, default: 0],
              let cannon = scene.cannonNodes[id] else { return }
        node.stopIdle()
        // Il suit des yeux le boulet qui part, en se bouchant les oreilles.
        let aim = cannon.barrel.zRotation
        node.look(at: cannon.position + CGPoint(x: cos(aim) * 200, y: sin(aim) * 200), in: layer)
        node.setPose(.earsCovered)
        var away = node.position - cannon.position
        let length = max(1, hypot(away.x, away.y))
        away = away * (5 / length)
        node.body.run(.sequence([.moveBy(x: away.x, y: away.y, duration: 0.05), .wait(forDuration: 0.25),
                                 .moveBy(x: -away.x, y: -away.y, duration: 0.1), .run { [weak node] in
            guard node?.pose == .earsCovered else { return }
            node?.setPose(.stand)
            node?.idle()
        }]), withKey: "recoil")
    }

    private func gunnerHit(_ id: Int) {
        guard let node = gunners[id] else { return }
        gunnerBusyUntil[id] = now + 1.5
        node.stopIdle()
        node.body.removeAction(forKey: "recoil")
        node.setPose(.sooty)
        scene.burst(at: node.position + CGPoint(x: 0, y: 10), color: UIColor(hex: 0x6A6A74), count: 5, reach: 20, smoke: true)
        say(.bricoloOuch)
    }

    /// Un ouvrier passager, qui apparaît le temps d'un gag puis s'efface.
    private func worker(at p: CGPoint, pose: CreaturePose = .stand, life: Double = 0.7, _ act: (CreatureNode) -> Void) {
        guard let node = spawn(.bricolo, at: p, pose: pose) else { return }
        node.alpha = 0
        node.run(.fadeIn(withDuration: 0.08))
        act(node)
        node.run(.sequence([.wait(forDuration: life), .fadeOut(withDuration: 0.2), .removeFromParent()]))
    }

    private func center(of cells: [Cell]) -> CGPoint {
        guard !cells.isEmpty else { return .zero }
        let sum = cells.reduce(CGPoint.zero) { $0 + scene.point($1.center) }
        return sum * (1 / CGFloat(cells.count))
    }

    // MARK: Sieste

    /// Appelé à chaque action du joueur.
    func touched() {
        idleTime = 0
        wake()
    }

    private func wake() {
        guard napping, let sleeper = guardians.first else { return }
        napping = false
        sleeper.hop(height: 14, then: .panic) { [weak sleeper] in
            sleeper?.run(.sequence([.wait(forDuration: 0.4), .run { [weak sleeper] in
                // S'il court déjà autour du cristal, c'est la fin de la panique qui le calmera.
                guard let sleeper, sleeper.action(forKey: "panic") == nil else { return }
                sleeper.setPose(.stand)
                sleeper.idle()
            }]))
        }
    }

    private func zzz(above node: CreatureNode) {
        let label = SKLabelNode(text: "z")
        label.fontName = "AvenirNext-HeavyItalic"
        label.fontSize = 13
        label.fontColor = .white
        label.position = node.position + CGPoint(x: 8, y: 16)
        layer.addChild(label)
        label.run(.sequence([
            .group([.moveBy(x: 10, y: 22, duration: 1.4), .scale(to: 1.6, duration: 1.4),
                    .sequence([.wait(forDuration: 0.9), .fadeOut(withDuration: 0.5)])]),
            .removeFromParent()
        ]))
    }

    // MARK: Boucle

    func handle(_ event: GameEvent) {
        switch event {
        case .enemyDestroyed(let p, _):
            let at = scene.point(p)
            eject(claimOrphans(near: at, within: cs * 1.5), from: at)
            glance(at: at, within: cs * 6)
        case .enemiesRetreat:
            retreat()
        case .keepDestroyed:
            castleFlee()
        case .explosion(let p, .playerHit):
            glance(at: scene.point(p), within: cs * 5)
        case .explosion(let p, .playerMiss):
            glance(at: scene.point(p), within: cs * 5)
            if let enemy = nearestEnemy(to: scene.point(p), within: cs * 2), enemy.crewTaunt() {
                say(.ronchonLaugh, cooldown: 1)
            }
        case .explosion(let p, .dust):
            let at = scene.point(p)
            if rare, nearestEnemy(to: at, within: cs * 0.5, where: { $0.kind == .catapult }) != nil {
                stowaway(from: at)
            }
        case .wallHit(let cell):
            if let ram = nearestEnemy(to: scene.point(cell.center), within: cs * 1.2, where: { $0.kind == .ram }),
               ram.crewPileUp() {
                say(.ronchonOuch, cooldown: 1)
            }
        case .crystalHit:
            guardiansPanic()
        case .shieldHit:
            say(.bricoloPhew, cooldown: 2)
            for node in guardians where node.action(forKey: "panic") == nil { node.hop(height: 6) }
        case .cannonFired(let id):
            gunnerFired(id)
        case .cannonHit(let id):
            gunnerHit(id)
        case .wallsPlaced(let cells):
            glance(at: center(of: cells), within: cs * 7)
            guard Bool.random() else { return }
            worker(at: center(of: cells), life: 0.9) { node in
                node.hop(height: 12, then: .cheer)
            }
            say(.bricoloTadaa, cooldown: 1.5)
        case .invalid(let cells):
            let onBoard = cells.filter { Board.contains($0) }
            guard !onBoard.isEmpty, now - lastNope > 1 else { return }
            lastNope = now
            worker(at: center(of: onBoard)) { node in
                node.shakeHead()
            }
            say(.bricoloNope)
        case .wallRepaired(let cell):
            let ouch = rare
            worker(at: scene.point(cell.center), life: ouch ? 1.4 : 1) { node in
                node.hop(height: 6) { [weak node] in node?.hop(height: 6) }
                if ouch {
                    node.run(.sequence([.wait(forDuration: 0.3), .run { [weak node] in
                        node?.setPose(.dizzy)
                        node?.hop(height: 10)
                    }]))
                }
            }
            if ouch { say(.bricoloOuch) }
        default:
            break
        }
    }

    /// Fin d'image : met à jour les canonniers, la sieste, les passagers clandestins, et fait fuir
    /// les équipages orphelins qu'aucun événement n'a réclamés.
    func endFrame(_ dt: Double) {
        for cannon in session.cannons {
            guard let node = gunners[cannon.id], now >= gunnerBusyUntil[cannon.id, default: 0] else { continue }
            if !cannon.isAlive, node.pose != .dizzy {
                node.stopIdle()
                node.setPose(.dizzy)
            } else if cannon.isAlive, node.pose == .dizzy || node.pose == .sooty {
                node.setPose(.stand)
                node.idle()
            }
        }

        updateStowaways()

        for node in orphans {
            node.runAway(to: exit(from: node.position))
        }
        orphans = []

        let closed = !session.territory.isEmpty
        if session.isBuilding, closed, !wasClosed { guardiansCheer(.bricoloTadaa) }
        wasClosed = closed

        guard session.isBuilding, !session.paused, session.result == nil else {
            idleTime = 0
            wake()
            return
        }
        idleTime += dt
        if !napping, idleTime > 8, let sleeper = guardians.first, sleeper.action(forKey: "panic") == nil {
            napping = true
            snoreTimer = 0
            sleeper.stopIdle()
            sleeper.setPose(.sleep)
        }
        if napping, let sleeper = guardians.first {
            snoreTimer -= dt
            if snoreTimer <= 0 {
                snoreTimer = 3
                zzz(above: sleeper)
                say(.bricoloSnore, cooldown: 2.5)
            }
        }
    }
}
