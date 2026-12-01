import CoreGraphics
import Foundation

struct Ballistics {
    var aim: CGPoint
    var impact: CGPoint
    var duration: Double
    var arc: Double
    var power: Double
}

extension GameSession {
    // MARK: Début et fin de siège

    func beginSiege() {
        phase = .siege
        let wave = level.wave(waveIndex)
        pendingSpawns = wave.spawns.sorted { $0.delay < $1.delay }
        timeRemaining = wave.duration
        siegeClock = 0
        shieldTime = upgrades.shieldDuration
        enemies = []
        projectiles = []
        for i in cannons.indices {
            cannons[i].cooldown = 0
            guard cannons[i].outpost else { continue }
            // Un canon avancé n'est armé que s'il est enclos au moment où le siège commence.
            cannons[i].armed = territory.contains(cannons[i].cell)
            if cannons[i].armed {
                events.append(.text(L("Canon avancé armé"), cannons[i].cell.center + CGPoint(x: 0, y: 0.8), .good))
            }
        }
        target = nil
        hasTarget = false
        audio.setTheme(.siege)
        castleHintShown = false
        if keepHP <= 0 {
            // Le château précédent est tombé : un autre prend sa place, différent du premier.
            raiseCastle(number: castleNumber + 1)
            events.append(.text(L("Un nouveau château approche !"), castle.keep.center + CGPoint(x: 0, y: 1.6), .bad))
        } else if waveIndex > 0 {
            repairCastle()
        }

        if tutorial == .rotate || tutorial == .place || tutorial == .finishBuild {
            tutorial = .selectCannon
        } else if tutorial == .repair {
            tutorial = nil
            store.data.tutorialDone = true
        }
        selectedCannon = tutorial == .selectCannon ? nil : cannons.first(where: { $0.isUsable })?.id

        let direction = rng.range(0...(2 * .pi))
        let strength = level.wind * rng.range(0.7...1.0)
        windBase = CGVector(dx: cos(direction) * strength, dy: sin(direction) * strength)

        let motto = L("Défends ton cristal, rase le château !")
        if let total = totalWaves, waveIndex >= total {
            showBanner(L("Assaut final"), L("Le château tient encore : rase-le !"))
        } else if let total = totalWaves {
            showBanner(L("Siège — vague %lld/%lld", waveIndex + 1, total), motto)
        } else {
            showBanner(L("Siège — vague %lld", waveIndex + 1), motto)
        }
        saveSnapshot()
        spawnDue()
        publishSiege()
        publishSeconds()
    }

    private func finishSiege() {
        if !enemies.isEmpty { events.append(.enemiesRetreat) }
        enemies = []
        projectiles = []
        pendingSpawns = []
        score += 250
        wavesCleared += 1
        waveIndex += 1
        events.append(.text(L("Vague repoussée +250"), level.crystal.center + CGPoint(x: 0, y: 1.2), .good))
        if let total = totalWaves, waveIndex >= total, !(razeToWin && keepHP > 0) {
            if case .alliance = mode {
                // La victoire est commune : il faut que l'allié ait lui aussi tenu.
                net.send(.cleared)
                if partnerCleared {
                    finish(victory: true)
                } else {
                    phase = .finished
                    waitingForPartner = true
                }
            } else {
                finish(victory: true)
            }
        } else {
            offerUpgrades()
        }
    }

    func updateSiege(_ dt: Double) {
        for i in cannons.indices {
            cannons[i].cooldown = max(0, cannons[i].cooldown - dt)
        }
        if !tutorialHoldsSiege {
            siegeClock += dt
            timeRemaining -= dt
            shieldTime = max(0, shieldTime - dt)
            spawnDue()
            attackTimer -= dt
            if attackTimer <= 0, !incomingAttacks.isEmpty {
                attackTimer = 2.5
                spawnAttack(incomingAttacks.removeFirst())
            }
            updateEnemies(dt)
            if keepHP > 0, enemies.isEmpty, pendingSpawns.isEmpty {
                // Sans engin pour le défendre, le donjon tire lui-même : le joueur qui le
                // bombarde n'est jamais tout à fait tranquille.
                keepTimer -= dt
                if keepTimer <= 0 {
                    fireCatapult(from: castle.keep.center)
                    keepTimer = level.keepInterval * tuning.enemyPace * rng.range(0.9...1.15)
                }
            }
        }
        updateProjectiles(dt)
        if tutorial == .freeFire, enemies.isEmpty, pendingSpawns.isEmpty { tutorial = .castle }
        publishSiege()
        publishSeconds()

        if castleFell {
            castleFell = false
            if razeToWin {
                finish(victory: true)
            } else {
                finishSiege()
            }
            return
        }
        if crystalHP <= 0 {
            finish(victory: false)
            return
        }
        let enemyShotsInFlight = projectiles.contains { !$0.kind.isPlayer }
        let cleared = pendingSpawns.isEmpty && enemies.isEmpty && !enemyShotsInFlight
        // Tant que le château tient, le siège dure jusqu'au bout du temps : une fois les engins
        // détruits, le joueur a le champ libre pour le bombarder.
        let nothingLeftToDo = keepHP <= 0 || keepGuarded
        if timeRemaining <= 0 || (cleared && nothingLeftToDo) {
            finishSiege()
        }
    }

    func publishSiege() {
        let remaining = enemies.count + pendingSpawns.count + remotePending
        if remaining != enemiesRemaining { enemiesRemaining = remaining }
        let shield = shieldTime > 0
        if shield != shieldActive { shieldActive = shield }
        let guarded = keepHP > 0 && (isReplica ? enemies.contains { $0.kind == .colossus } : colossusGuards)
        if guarded != keepGuarded { keepGuarded = guarded }
        publishCannons()
        var fireable = false
        if let id = selectedCannon, let cannon = cannons.first(where: { $0.id == id }) {
            fireable = cannon.isUsable && cannon.cooldown <= 0 && target != nil
                && tutorial != .selectCannon && tutorial != .aim
        }
        if fireable != canFire { canFire = fireable }
    }

    func publishCannons() {
        let states = cannons.map { CannonStatus(id: $0.id, alive: $0.isAlive, ready: $0.cooldown <= 0, armed: $0.armed) }
        if states != cannonStates { cannonStates = states }
    }

    // MARK: Commandes du joueur

    /// Toucher du champ de bataille : un canon se sélectionne, tout autre point devient la cible.
    /// Retourne vrai si le toucher a sélectionné un canon.
    @discardableResult
    func siegeTouch(at point: CGPoint, began: Bool) -> Bool {
        guard phase == .siege, !paused else { return false }
        if began, let cannon = cannons.first(where: { $0.isUsable && $0.cell.center.distance(to: point) < 0.8 }) {
            selectCannon(cannon.id)
            return true
        }
        if tutorial == .selectCannon { return false }
        setTarget(point)
        return false
    }

    func selectCannon(_ id: Int) {
        guard phase == .siege, let cannon = cannons.first(where: { $0.id == id }), cannon.isUsable else { return }
        if selectedCannon != id {
            selectedCannon = id
            audio.play(.tap)
            Haptics.light()
        }
        if tutorial == .selectCannon { tutorial = .aim }
        publishAim()
    }

    func setTarget(_ point: CGPoint) {
        guard phase == .siege, let id = selectedCannon,
              let cannon = cannons.first(where: { $0.id == id }) else { return }
        let from = cannon.cell.center
        var delta = point - from
        let range = upgrades.cannonRange
        if delta.length > range { delta = delta * (range / delta.length) }
        target = from + delta
        if !hasTarget {
            hasTarget = true
            Haptics.light()
        }
        if tutorial == .aim { tutorial = .fire }
        publishAim()
    }

    func publishAim() {
        guard let shot = currentBallistics() else { return }
        let power = Int((shot.power * 100).rounded())
        // Angle de tir tendu correspondant à cette fraction de la portée maximale.
        let angle = Int((0.5 * asin(min(1, shot.power)) * 180 / .pi).rounded())
        if power != aimPower { aimPower = power }
        if angle != aimAngle { aimAngle = angle }
    }

    /// Trajectoire prévue pour le canon sélectionné, dérive du vent comprise.
    func currentBallistics() -> Ballistics? {
        guard let id = selectedCannon, let cannon = cannons.first(where: { $0.id == id }),
              let aim = target else { return nil }
        return ballistics(from: cannon.cell.center, aim: aim)
    }

    func ballistics(from: CGPoint, aim: CGPoint) -> Ballistics {
        let range = upgrades.cannonRange
        var delta = aim - from
        if delta.length > range { delta = delta * (range / delta.length) }
        let distance = Double(delta.length)
        let duration = 0.7 + distance * 0.11
        let clamped = from + delta
        let impact = clamped + CGPoint(x: wind.dx * duration, y: wind.dy * duration)
        return Ballistics(aim: clamped, impact: impact, duration: duration,
                          arc: 0.5 + distance * 0.16, power: distance / range)
    }

    func fire() {
        guard phase == .siege, !paused || mode.isMultiplayer, canFire,
              let id = selectedCannon, let index = cannons.firstIndex(where: { $0.id == id }),
              let aim = target else { return }
        if isReplica {
            // L'invité demande le tir à l'hôte ; l'effet visuel reviendra avec son instantané.
            net.send(.fire(id, aim))
            cannons[index].cooldown = Cannon.reload
            Haptics.medium()
        } else {
            launchShell(from: index, aim: aim)
        }
        if tutorial == .fire { tutorial = .freeFire }

        // Passe au prochain canon prêt pour enchaîner les tirs sans manipulation.
        if let other = cannons.first(where: { $0.isUsable && $0.cooldown <= 0 }) {
            selectedCannon = other.id
        }
        publishSiege()
    }

    func launchShell(from index: Int, aim: CGPoint) {
        let id = cannons[index].id
        let from = cannons[index].cell.center
        let shot = ballistics(from: from, aim: aim)
        let scatter = CGPoint(x: rng.range(-0.12...0.12), y: rng.range(-0.12...0.12))
        let impact = shot.impact + scatter
        addProjectile(.shell, from: from, to: impact, duration: shot.duration,
                      damage: upgrades.shellDamage, arc: shot.arc)

        let fragments = upgrades.fragments
        for k in 0..<fragments {
            let angle = 2 * Double.pi * Double(k) / Double(fragments) + rng.range(0...1)
            let radius = rng.range(0.9...1.5)
            let offset = CGPoint(x: cos(angle) * radius, y: sin(angle) * radius)
            addProjectile(.fragment, from: from, to: impact + offset,
                          duration: shot.duration + 0.12 + 0.05 * Double(k),
                          damage: max(1, upgrades.shellDamage / 2), arc: shot.arc * 1.1)
        }

        cannons[index].cooldown = Cannon.reload
        cannons[index].angle = atan2(impact.y - from.y, impact.x - from.x)
        events.append(.cannonFired(id))
        audio.play(.fire)
        Haptics.medium()
    }

    func addProjectile(_ kind: ProjectileKind, from: CGPoint, to: CGPoint, duration: Double, damage: Int, arc: Double) {
        projectiles.append(Projectile(id: nextID, kind: kind, from: from, to: to,
                                      duration: duration, damage: damage, arc: arc))
        nextID += 1
    }

    // MARK: Ennemis

    private func spawnDue() {
        while let spec = pendingSpawns.first, spec.delay <= siegeClock {
            pendingSpawns.removeFirst()
            spawn(spec)
        }
    }

    /// Engin envoyé par l'adversaire en duel. Les engins fixes prennent un îlot libre ;
    /// s'il n'y en a plus, c'est un bélier qui arrive à la place.
    private func spawnAttack(_ kind: EnemyKind) {
        var kind = kind
        var slot = rng.int(3)
        if kind.isStationary {
            let taken = Set(enemies.filter { $0.kind.isStationary }.map { Cell.containing($0.pos) })
            let free = castle.slots.indices.filter { !taken.contains(castle.slots[$0]) }
            if free.isEmpty {
                kind = .ram
            } else {
                slot = free[rng.int(free.count)]
            }
        }
        spawn(SpawnSpec(kind: kind, slot: slot, delay: 0, armored: false))
        events.append(.text(L("Renfort ennemi !"), castle.keep.center + CGPoint(x: 0, y: 2.2), .bad))
    }

    private func spawn(_ spec: SpawnSpec) {
        // Le blindage ajoute moitié plus de résistance (réglé par simulation : le double rendait
        // les derniers niveaux ingagnables).
        let hp = spec.armored ? spec.kind.baseHP * 3 / 2 : spec.kind.baseHP
        let laneY = [2.5, 5.5, 8.5][spec.slot % 3]
        let sallyX = Double(EnemyCastle.firstColumn) - 0.2
        var enemy = Enemy(id: nextID, kind: spec.kind, armored: spec.armored, hp: hp, maxHP: hp, pos: .zero)
        nextID += 1
        switch spec.kind {
        case .catapult, .ballista, .colossus:
            enemy.pos = castle.slots[spec.slot % castle.slots.count].center
            enemy.timer = (spec.kind == .ballista ? 2.0 : 2.5) + rng.range(0...2)
            enemy.attackTimer = 9
        case .sapper:
            // Sapeurs et béliers sortent au pied du château, puis chargent après un temps d'arrêt
            // (celui qu'il leur fallait autrefois pour traverser le vide).
            enemy.pos = CGPoint(x: sallyX, y: laneY)
            enemy.hold = (Double(Board.cols) - 0.4 - sallyX) / 1.7
        case .ram:
            enemy.pos = CGPoint(x: sallyX, y: laneY)
            enemy.hold = (Double(Board.cols) - 0.4 - sallyX) / 0.9
            enemy.attackTimer = 0.6
        case .airship:
            enemy.pos = CGPoint(x: Double(Board.cols) - 0.3, y: laneY)
            // Le dirigeable contourne l'enceinte pour frapper l'arrière, hors de la ligne de front.
            let side: Double = spec.slot % 2 == 0 ? 1 : -1
            let behind = level.crystal.center + CGPoint(x: -Double(level.ringHalfWidth) - 1.2, y: 2.0 * side)
            enemy.home = behind
            enemy.alt = behind + CGPoint(x: 0, y: -4.0 * side)
            enemy.attackTimer = 1.5
        }
        enemies.append(enemy)
        enemiesSpawned += 1
    }

    private func updateEnemies(_ dt: Double) {
        for i in enemies.indices {
            var enemy = enemies[i]
            enemy.flash = max(0, enemy.flash - dt)
            switch enemy.kind {
            case .catapult:
                enemy.timer -= dt
                if enemy.timer <= 0 {
                    fireCatapult(from: enemy.pos)
                    enemy.timer = (5.5 + rng.range(-0.6...0.8)) * tuning.enemyPace
                }
            case .ballista:
                enemy.timer -= dt
                if enemy.timer <= 0 {
                    fireBallista(from: enemy.pos)
                    enemy.timer = (4.2 + rng.range(-0.4...0.6)) * tuning.enemyPace
                }
            case .ram:
                updateRam(&enemy, dt)
            case .airship:
                updateAirship(&enemy, dt)
            case .sapper:
                updateSapper(&enemy, dt)
            case .colossus:
                // Salve de trois rochers, et un bélier largué à intervalles réguliers.
                enemy.timer -= dt
                if enemy.timer <= 0 {
                    for _ in 0..<3 { fireCatapult(from: enemy.pos) }
                    enemy.timer = 7 * tuning.enemyPace
                }
                enemy.attackTimer -= dt
                if enemy.attackTimer <= 0 {
                    enemy.attackTimer = 16
                    pendingSpawns.insert(SpawnSpec(kind: .ram, slot: rng.int(3), delay: siegeClock, armored: false), at: 0)
                }
            }
            enemies[i] = enemy
        }
        // Les sapeurs qui ont explosé disparaissent sans rapporter de points.
        enemies.removeAll { $0.hp <= 0 }
    }

    /// Le sapeur court vers le rempart et s'y fait sauter : il détruit le mur visé et ses voisins.
    private func updateSapper(_ enemy: inout Enemy, _ dt: Double) {
        if let hold = enemy.hold, hold > 0 {
            enemy.hold = hold - dt
            return
        }
        enemy.timer -= dt
        if enemy.timer <= 0 || enemy.path.isEmpty {
            enemy.path = ramPath(from: Cell.containing(enemy.pos))
            enemy.timer = 0.5
        }
        guard let next = enemy.path.first else { return }
        if next == level.crystal || walls[next] != nil {
            // Le mur visé saute ; ses voisins sont seulement ébranlés (réglé par simulation).
            damageWall(next, 3)
            for cell in next.neighbors4 where walls[cell] != nil {
                damageWall(cell, 1)
            }
            if next == level.crystal { damageCrystal(12) }
            events.append(.enemyDestroyed(enemy.pos, .sapper))
            audio.play(.enemyDown)
            enemy.hp = 0
            return
        }
        let delta = next.center - enemy.pos
        let step = 1.7 * dt
        if Double(delta.length) <= step {
            enemy.pos = next.center
            enemy.path.removeFirst()
        } else {
            enemy.pos = enemy.pos + delta * (step / Double(delta.length))
            enemy.heading = atan2(delta.y, delta.x)
        }
    }

    /// Murs qui ferment réellement l'enceinte : ce sont eux que visent les engins de siège.
    private func targetableWalls() -> [Cell] {
        let all = walls.keys.sorted { ($0.c, $0.r) < ($1.c, $1.r) }
        guard enclosed else { return all }
        let ring = all.filter { cell in cell.neighbors8.contains(where: { territory.contains($0) }) }
        return ring.isEmpty ? all : ring
    }

    func fireCatapult(from: CGPoint) {
        let candidates = targetableWalls()
        var aim = level.crystal.center
        // Une brèche ouverte est exploitée : la catapulte vise alors souvent le cristal lui-même.
        let goesForCrystal = !enclosed && rng.chance(0.6)
        if !goesForCrystal, !candidates.isEmpty {
            aim = candidates[rng.int(candidates.count)].center
        }
        aim = aim + CGPoint(x: rng.range(-0.55...0.55), y: rng.range(-0.55...0.55))
        let distance = Double(from.distance(to: aim))
        addProjectile(.boulder, from: from, to: aim, duration: 2.1 + distance * 0.05, damage: 2, arc: 3.0)
        events.append(.explosion(from, .dust))
    }

    private func fireBallista(from: CGPoint) {
        let alive = cannons.filter { $0.isUsable }
        var aim: CGPoint
        if !alive.isEmpty {
            aim = alive[rng.int(alive.count)].cell.center
        } else {
            let candidates = targetableWalls()
            aim = candidates.isEmpty ? level.crystal.center : candidates[rng.int(candidates.count)].center
        }
        aim = aim + CGPoint(x: rng.range(-0.3...0.3), y: rng.range(-0.3...0.3))
        let distance = Double(from.distance(to: aim))
        addProjectile(.bolt, from: from, to: aim, duration: 0.9 + distance * 0.03, damage: 1, arc: 0.7)
    }

    private func updateRam(_ enemy: inout Enemy, _ dt: Double) {
        if let hold = enemy.hold, hold > 0 {
            enemy.hold = hold - dt
            return
        }
        enemy.timer -= dt
        if enemy.timer <= 0 || enemy.path.isEmpty {
            enemy.path = ramPath(from: Cell.containing(enemy.pos))
            enemy.timer = 0.6
        }
        guard let next = enemy.path.first else { return }

        if next == level.crystal {
            enemy.attackTimer -= dt
            if enemy.attackTimer <= 0 {
                damageCrystal(6)
                enemy.attackTimer = 1.5
            }
            return
        }
        if walls[next] != nil {
            enemy.attackTimer -= dt
            if enemy.attackTimer <= 0 {
                damageWall(next, 1)
                enemy.attackTimer = 1.1
            }
            return
        }
        let goal = next.center
        let delta = goal - enemy.pos
        let step = 0.9 * dt
        if Double(delta.length) <= step {
            enemy.pos = goal
            enemy.path.removeFirst()
        } else {
            enemy.pos = enemy.pos + delta * (step / Double(delta.length))
            enemy.heading = atan2(delta.y, delta.x)
        }
    }

    /// Chemin le moins coûteux vers le cristal. Traverser un mur coûte cher : le bélier
    /// emprunte donc une brèche si elle existe, sinon il enfonce le mur le plus direct.
    private func ramPath(from start: Cell) -> [Cell] {
        let cols = Board.cols, rows = Board.rows
        let clamped = Cell(min(max(start.c, 0), cols - 1), min(max(start.r, 0), rows - 1))
        let goal = level.crystal
        func index(_ cell: Cell) -> Int { cell.r * cols + cell.c }
        let count = cols * rows
        var dist = [Double](repeating: .infinity, count: count)
        var prev = [Int](repeating: -1, count: count)
        var done = [Bool](repeating: false, count: count)
        dist[index(clamped)] = 0

        while true {
            var best = -1
            var bestDist = Double.infinity
            for i in 0..<count where !done[i] && dist[i] < bestDist {
                bestDist = dist[i]
                best = i
            }
            if best < 0 || best == index(goal) { break }
            done[best] = true
            let cell = Cell(best % cols, best / cols)
            for neighbor in cell.neighbors4 where Board.contains(neighbor) {
                let j = index(neighbor)
                if done[j] { continue }
                let cost = walls[neighbor].map { 6.0 + Double($0) } ?? 1.0
                if bestDist + cost < dist[j] {
                    dist[j] = bestDist + cost
                    prev[j] = best
                }
            }
        }

        var path: [Cell] = []
        var cursor = index(goal)
        while cursor >= 0 && cursor != index(clamped) {
            path.append(Cell(cursor % cols, cursor / cols))
            cursor = prev[cursor]
        }
        return path.reversed()
    }

    private func updateAirship(_ enemy: inout Enemy, _ dt: Double) {
        let goal = enemy.arrived ? (enemy.towardAlt ? enemy.alt : enemy.home) : enemy.home
        let delta = goal - enemy.pos
        let step = (enemy.arrived ? 0.5 : 1.4) * dt
        if Double(delta.length) <= step {
            enemy.pos = goal
            if enemy.arrived { enemy.towardAlt.toggle() }
            enemy.arrived = true
        } else {
            enemy.pos = enemy.pos + delta * (step / Double(delta.length))
        }
        guard enemy.arrived else { return }

        enemy.attackTimer -= dt
        if enemy.attackTimer <= 0 {
            enemy.attackTimer = 3.8 * tuning.enemyPace
            var aim: CGPoint?
            if !enclosed && rng.chance(0.5) {
                aim = level.crystal.center
            } else {
                let origin = enemy.pos
                aim = walls.keys
                    .filter { $0.center.distance(to: origin) < 3.2 }
                    .min { $0.center.distance(to: origin) < $1.center.distance(to: origin) }?
                    .center
            }
            if let aim {
                addProjectile(.bomb, from: enemy.pos, to: aim, duration: 0.9, damage: 2, arc: 0.4)
            }
        }
    }

    // MARK: Projectiles et dégâts

    private func updateProjectiles(_ dt: Double) {
        for i in projectiles.indices {
            projectiles[i].elapsed += dt
        }
        let landed = projectiles.filter { $0.elapsed >= $0.duration }
        guard !landed.isEmpty else { return }
        projectiles.removeAll { $0.elapsed >= $0.duration }
        for projectile in landed {
            resolveImpact(projectile)
        }
    }

    private func resolveImpact(_ p: Projectile) {
        if p.kind.isPlayer {
            let blast = upgrades.blastRadius * (p.kind == .fragment ? 0.8 : 1)
            var hit = false
            for i in enemies.indices where Double(enemies[i].pos.distance(to: p.to)) <= blast + enemies[i].kind.radius {
                enemies[i].hp -= p.damage
                enemies[i].flash = 0.15
                hit = true
            }
            let dead = enemies.filter { $0.hp <= 0 }
            enemies.removeAll { $0.hp <= 0 }
            for enemy in dead {
                let points = Int(Double(enemy.kind.score) * (enemy.armored ? 1.5 : 1))
                score += points
                enemiesDestroyed += 1
                if enemy.kind == .colossus { bossesDestroyed += 1 }
                if case .duel = mode {
                    net.send(.attack(enemy.kind))
                } else if case .alliance = mode {
                    supportProgress += 1
                    if supportProgress % 3 == 0 { supportCharges += 1 }
                }
                events.append(.enemyDestroyed(enemy.pos, enemy.kind))
                events.append(.text("+\(points)", enemy.pos + CGPoint(x: 0, y: 0.8), .good))
                audio.play(.enemyDown)
                Haptics.heavy()
            }
            if strikeCastle(p, blast: blast) { hit = true }
            events.append(.explosion(p.to, hit ? .playerHit : .playerMiss))
            if dead.isEmpty { audio.play(.impact, volume: hit ? 0.9 : 0.4) }
            return
        }

        let cell = Cell.containing(p.to)
        if p.to.distance(to: level.crystal.center) < 0.75 {
            events.append(.explosion(p.to, .enemyHit))
            damageCrystal(p.kind.crystalDamage)
        } else if walls[cell] != nil {
            events.append(.explosion(p.to, .enemyHit))
            damageWall(cell, p.damage)
        } else if let index = cannons.firstIndex(where: { $0.cell == cell && $0.isAlive }) {
            cannons[index].hp -= 1
            events.append(.explosion(p.to, .enemyHit))
            events.append(.cannonHit(cannons[index].id))
            audio.play(.impact)
            Haptics.medium()
            if !cannons[index].isAlive {
                events.append(.text(L("Canon hors service"), p.to + CGPoint(x: 0, y: 0.8), .bad))
                if selectedCannon == cannons[index].id {
                    selectedCannon = cannons.first(where: { $0.isUsable })?.id
                }
            }
        } else {
            events.append(.explosion(p.to, .dust))
            audio.play(.impact, volume: 0.3)
        }
    }

    /// Obus du joueur sur le château ennemi : le mur touché encaisse, et le donjon aussi s'il
    /// est à portée du souffle — à condition que son enceinte soit percée.
    private func strikeCastle(_ p: Projectile, blast: Double) -> Bool {
        guard keepHP > 0 else { return false }
        var hit = false
        let cell = Cell.containing(p.to)
        if let hp = enemyWalls[cell] {
            hit = true
            if hp - p.damage <= 0 {
                enemyWalls[cell] = nil
                events.append(.enemyWallDestroyed(cell))
                audio.play(.wallBreak)
                score += 20
                let wasClosed = castleEnclosed
                recomputeCastle()
                if wasClosed && !castleEnclosed {
                    events.append(.text(L("Brèche ennemie !"), cell.center + CGPoint(x: 0, y: 0.8), .good))
                    Haptics.success()
                }
            } else {
                enemyWalls[cell] = hp - p.damage
                enemyWallsVersion += 1
                events.append(.enemyWallHit(cell))
            }
        }
        guard Double(p.to.distance(to: castle.keep.center)) <= blast + 0.6 else { return hit }
        if colossusGuards || castleEnclosed {
            events.append(.keepShield)
            audio.play(.shield)
            if !castleHintShown {
                castleHintShown = true
                let hint = colossusGuards ? L("Le Colosse protège le donjon") : L("Perce d’abord le rempart !")
                events.append(.text(hint, castle.keep.center + CGPoint(x: 0, y: 1.6), .neutral))
            }
            return hit
        }
        keepHP = max(0, keepHP - p.damage)
        events.append(.keepHit)
        if keepHP <= 0 { razeCastle() }
        return true
    }

    private func razeCastle() {
        let bonus = 500 + 100 * castleNumber
        score += bonus
        for cell in enemyWalls.keys { events.append(.enemyWallDestroyed(cell)) }
        enemyWalls = [:]
        events.append(.keepDestroyed)
        events.append(.text(L("Château rasé +%lld", bonus), castle.keep.center + CGPoint(x: 0, y: 1.6), .good))
        audio.play(.enemyDown)
        Haptics.heavy()
        recomputeCastle()
        castleFell = true
    }

    func damageWall(_ cell: Cell, _ amount: Int) {
        guard let hp = walls[cell] else { return }
        let remaining = hp - amount
        if remaining <= 0 {
            walls[cell] = nil
            events.append(.wallDestroyed(cell))
            audio.play(.wallBreak)
            Haptics.medium()
            let wasEnclosed = enclosed
            recomputeTerritory()
            if wasEnclosed && !enclosed {
                events.append(.text(L("Brèche !"), cell.center + CGPoint(x: 0, y: 0.8), .bad))
            }
        } else {
            walls[cell] = remaining
            wallsVersion += 1
            events.append(.wallHit(cell))
            audio.play(.impact, volume: 0.7)
        }
    }

    func damageCrystal(_ amount: Int, ignoreShield: Bool = false) {
        if shieldTime > 0 && !ignoreShield {
            events.append(.shieldHit)
            audio.play(.shield)
            return
        }
        let scaled = max(1, Int((Double(amount) * tuning.crystalDamage).rounded()))
        crystalHP = max(0, crystalHP - scaled)
        events.append(.crystalHit)
        audio.play(.crystalHit)
        Haptics.heavy()
    }
}
