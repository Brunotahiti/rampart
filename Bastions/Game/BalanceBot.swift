#if DEBUG
import CoreGraphics
import Foundation

/// Outil de réglage, absent des versions Release. `-debugBalance <n>` joue chaque niveau de
/// campagne n fois sans affichage, avec un joueur automatique volontairement imparfait
/// (délai entre deux actions, erreur de visée), puis imprime le taux de victoire.
/// Ce n'est pas un substitut à de vraies parties : il sert à repérer les niveaux aberrants.
enum BalanceBot {
    private static let step = 0.05
    private static let buildDelay = 1.3
    private static let fireDelay = 1.5
    private static let aimError = 0.45

    static func runIfRequested() {
        let arguments = ProcessInfo.processInfo.arguments
        guard let index = arguments.firstIndex(of: "-debugBalance") else { return }
        let runs = arguments.indices.contains(index + 1) ? Int(arguments[index + 1]) ?? 6 : 6
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
            ProgressStore.shared.data.tutorialDone = true
            for level in LevelCatalog.campaign.indices {
                var wins = 0, crystal = 0, stars = 0, destroyed = 0, spawned = 0, waves = 0, held = 0, dealt = 0
                for run in 0..<runs {
                    let outcome = play(level, seed: UInt64(level * 1000 + run + 1))
                    wins += outcome.victory ? 1 : 0
                    crystal += outcome.crystalPercent
                    stars += outcome.stars
                    destroyed += outcome.enemiesDestroyed
                    spawned += outcome.spawned
                    waves += outcome.waves
                    held += outcome.held ? 1 : 0
                    dealt += outcome.dealt
                }
                print("BALANCE niveau=\(level + 1) victoires=\(wins)/\(runs) cristal=\(crystal / runs)% " +
                      "etoiles=\(String(format: "%.1f", Double(stars) / Double(runs))) " +
                      "engins=\(destroyed)/\(spawned) " +
                      "vagues=\(String(format: "%.1f", Double(waves) / Double(runs)))/\(LevelCatalog.campaign[level].waves.count) " +
                      "tenu=\(held)/\(runs) donjon=\(dealt / runs)")
            }
            print("BALANCE fin")
            fflush(stdout)
            exit(0)
        }
    }

    private static func play(_ level: Int, seed: UInt64) -> (victory: Bool, crystalPercent: Int, stars: Int, enemiesDestroyed: Int, spawned: Int, waves: Int, held: Bool, dealt: Int) {
        // Graine fixe : la partie ne dépend plus de l'heure, seulement du niveau et du numéro d'essai.
        let session = GameSession(mode: .campaign(level), store: ProgressStore.shared, seed: seed)
        var rng = SeededRNG(seed: seed)
        var wait = 0.0
        var rotations = 0
        var steps = 0
        // `held` : le cristal a tenu toutes les vagues prévues. `dealt` : dégâts infligés au
        // donjon pendant ces vagues-là (avec `-debugKeep 9999`, la mesure n'est jamais écourtée).
        let planned = session.level.waves.count
        var held = false
        var dealt = 0
        while session.result == nil && steps < 400_000 {
            if session.waveIndex < planned { dealt = session.keepMaxHP - session.keepHP }
            if session.waveIndex >= planned {
                held = true
                if session.keepMaxHP > 5000 { break }
            }
            session.update(step)
            session.events.removeAll()
            steps += 1
            wait -= step
            guard wait <= 0 else { continue }
            switch session.phase {
            case .build, .repair:
                wait = buildDelay
                build(session, &rotations)
            case .siege:
                wait = fireDelay
                shoot(session, &rng)
            case .upgradeChoice:
                if let choice = session.upgradeChoices.first { session.chooseUpgrade(choice) }
            case .finished:
                break
            }
        }
        let result = session.result
        if result?.victory == true {
            held = true
            dealt = session.keepMaxHP
        }
        return (result?.victory ?? false, result?.crystalPercent ?? 0, result?.stars ?? 0,
                session.enemiesDestroyed, session.enemiesSpawned, session.waveIndex + 1, held, dealt)
    }

    /// Une action de construction : réparer un mur fissuré, sinon reboucher une brèche du rempart.
    private static func build(_ session: GameSession, _ rotations: inout Int) {
        let maxHP = session.upgrades.wallMaxHP
        // Le mur fissuré le plus en haut à gauche : un ordre fixe, pas celui du dictionnaire,
        // qui change à chaque lancement.
        if session.repairCharges > 0,
           let cracked = session.walls.filter({ $0.value < maxHP }).keys.min(by: { ($0.r, $0.c) < ($1.r, $1.c) }) {
            session.hammer(at: cracked)
            return
        }
        if session.enclosed || session.piecesLeft == 0 {
            session.finishBuilding()
            return
        }
        let gaps = session.level.ringCells().filter { session.land.contains($0) && session.walls[$0] == nil }
        if let spot = gaps.first(where: { session.footprint(at: $0).valid }) {
            session.place(at: spot)
            rotations = 0
        } else if rotations < 3 {
            session.rotate()
            rotations += 1
        } else if rotations == 3 {
            session.swapPieces()
            rotations += 1
        } else {
            // Pièce inutilisable ici : on la pose à l'écart pour passer à la suivante.
            let spare = session.land.sorted { ($0.c, $0.r) < ($1.c, $1.r) }.first { session.footprint(at: $0).valid }
            if let spare { session.place(at: spare) } else { session.finishBuilding() }
            rotations = 0
        }
    }

    private static func shoot(_ session: GameSession, _ rng: inout SeededRNG) {
        let ready = session.cannons.filter { $0.isUsable && $0.cooldown <= 0 }
        guard var cannon = ready.first else { return }
        let range = session.upgrades.cannonRange
        // Comme un joueur, il prend un canon à portée de ce qu'il vise.
        func pick(for goal: CGPoint) {
            if let near = ready.first(where: { Double($0.cell.center.distance(to: goal)) <= range }) { cannon = near }
        }
        let crystal = session.level.crystal.center
        // Priorité au danger immédiat : béliers proches, puis dirigeables, puis engins fixes.
        func threat(_ enemy: Enemy) -> Double {
            switch enemy.kind {
            case .ram: return Double(enemy.pos.distance(to: crystal))
            case .airship: return 20
            case .catapult: return 30
            case .ballista: return 40
            case .sapper: return Double(enemy.pos.distance(to: crystal)) - 3
            case .colossus: return 25
            }
        }
        let worst = session.enemies.min(by: { threat($0) < threat($1) })
        // Le château d'en face : toujours quand rien d'autre ne menace, de temps en temps
        // quand il ne reste que des engins fixes, jamais tant qu'un engin court vers le rempart.
        let mobile = worst.map { !$0.kind.isStationary } ?? false
        if let spot = session.castleAimPoint(), !mobile, worst == nil || rng.chance(0.15) {
            pick(for: spot)
            session.selectCannon(cannon.id)
            let flight = session.ballistics(from: cannon.cell.center, aim: spot).duration
            // Une cible immobile se vise mieux qu'un engin : l'erreur est réduite.
            session.setTarget(CGPoint(
                x: spot.x - session.wind.dx * flight + rng.range(-aimError...aimError) * 0.7,
                y: spot.y - session.wind.dy * flight + rng.range(-aimError...aimError) * 0.7
            ))
            session.update(0)
            session.fire()
            return
        }
        guard let enemy = worst else { return }
        pick(for: enemy.pos)
        session.selectCannon(cannon.id)
        let flight = session.ballistics(from: cannon.cell.center, aim: enemy.pos).duration
        // Comme un joueur, il vise en avant des cibles qui courent — sans anticiper parfaitement.
        var lead = CGPoint.zero
        if enemy.kind == .ram || enemy.kind == .sapper, (enemy.hold ?? 0) <= 0,
           let next = enemy.path.first, session.walls[next] == nil {
            let speed = enemy.kind == .sapper ? 1.7 : 0.9
            lead = CGPoint(x: cos(enemy.heading) * speed * flight * 0.8, y: sin(enemy.heading) * speed * flight * 0.8)
        }
        let aim = CGPoint(
            x: enemy.pos.x + lead.x - session.wind.dx * flight + rng.range(-aimError...aimError),
            y: enemy.pos.y + lead.y - session.wind.dy * flight + rng.range(-aimError...aimError)
        )
        session.setTarget(aim)
        session.update(0)
        session.fire()
    }
}
#endif
