import CoreGraphics
import Foundation

enum GamePhase: String, Codable {
    case build, siege, repair, upgradeChoice, finished
}

enum BuildTool {
    case piece, hammer
}

enum TutorialStep {
    case rotate, place, finishBuild, selectCannon, aim, fire, freeFire, repair

    var text: String {
        switch self {
        case .rotate: return L("Voici ta pièce de rempart. Touche « Pivoter » pour la tourner.")
        case .place: return L("Touche la brèche à droite du rempart pour y poser la pièce et fermer l’enceinte.")
        case .finishBuild: return L("Enceinte fermée, le cristal est protégé ! Touche « Terminer » pour lancer le siège.")
        case .selectCannon: return L("Une catapulte approche. Touche l’un de tes canons pour le sélectionner.")
        case .aim: return L("Touche la catapulte ennemie : la courbe en pointillés montre où tombera ton tir.")
        case .fire: return L("Touche « FEU » pour tirer !")
        case .freeFire: return L("Continue : détruis la catapulte avant qu’elle n’ouvre une brèche.")
        case .repair: return L("Répare les murs fissurés avec le marteau et rebouche les brèches avec tes pièces.")
        }
    }
}

struct PhaseBanner: Equatable {
    var id: Int
    var title: String
    var subtitle: String
}

struct GameResult {
    var victory: Bool
    var score: Int
    var stars: Int
    var shards: Int
    var enemiesDestroyed: Int
    var wavesCleared: Int
    var crystalPercent: Int
    var best: Int
    var isBest: Bool
}

private struct BuildSnapshot {
    var walls: [Cell: Int]
    var current: Piece
    var next: Piece
    var piecesLeft: Int
    var repairCharges: Int
    var rng: SeededRNG
    var opening: [PieceShape]
}

/// État et règles d'une partie. La scène SpriteKit se contente de le dessiner ;
/// l'interface SwiftUI observe les propriétés publiées.
final class GameSession: ObservableObject {
    static let crystalMaxHP = 100

    let mode: GameMode
    let level: LevelDefinition
    let land: Set<Cell>
    let store: ProgressStore
    let audio = AudioManager.shared

    // MARK: État observé par l'interface

    @Published var phase: GamePhase = .build
    @Published var secondsLeft = 0
    @Published var crystalHP = GameSession.crystalMaxHP
    @Published var score = 0
    @Published var waveIndex = 0
    @Published var currentPiece = Piece(shape: .dot)
    @Published var nextPiece = Piece(shape: .dot)
    @Published var piecesLeft = 0
    @Published var repairCharges = 0
    @Published var tool: BuildTool = .piece
    @Published var canUndo = false
    @Published var enclosed = false
    @Published var selectedCannon: Int?
    @Published var hasTarget = false
    @Published var canFire = false
    @Published var aimPower = 0
    @Published var aimAngle = 0
    @Published var windStrength = 0
    @Published var windAngle = 0.0
    @Published var shieldActive = false
    @Published var paused = false {
        // Mettre en pause enregistre l'état exact : quitter l'app ne fait rien perdre.
        didSet { if paused && !oldValue { saveSnapshot() } }
    }
    @Published var upgradeChoices: [UpgradeKind] = []
    @Published var result: GameResult?
    @Published var tutorial: TutorialStep?
    @Published var banner: PhaseBanner?
    @Published var enemiesRemaining = 0
    @Published var cannonStates: [CannonStatus] = []
    // Deux joueurs
    @Published var partnerCrystal = GameSession.crystalMaxHP
    @Published var supportCharges = 0
    @Published var waitingForPartner = false

    // MARK: État du monde, lu par la scène à chaque image

    var walls: [Cell: Int] = [:]
    var wallsVersion = 0
    var territory: Set<Cell> = []
    var cannons: [Cannon] = []
    var enemies: [Enemy] = []
    var projectiles: [Projectile] = []
    var wind = CGVector.zero
    var target: CGPoint?
    var events: [GameEvent] = []
    var runUpgrades: [UpgradeKind: Int] = [:]
    var upgrades: UpgradeLevels

    var timeRemaining = 0.0
    var clock = 0.0
    var siegeClock = 0.0
    var shieldTime = 0.0
    var pendingSpawns: [SpawnSpec] = []
    var windBase = CGVector.zero
    var rng: SeededRNG
    var nextID = 1
    var enemiesDestroyed = 0
    var enemiesSpawned = 0
    var wavesCleared = 0

    let net = MultiplayerService.shared
    var incomingAttacks: [EnemyKind] = []
    var attackTimer = 0.0
    var supportProgress = 0
    var partnerCleared = false
    private var statusTimer = 0.0
    private var choiceTimer = 0.0

    private var openingQueue: [PieceShape] = []
    private var undoStack: [BuildSnapshot] = []
    private var bannerCount = 0

    var isBuilding: Bool { phase == .build || phase == .repair }
    var totalWaves: Int? { level.totalWaves }

    private var isTutorialRun: Bool {
        mode == .campaign(0) && !store.data.tutorialDone
    }

    /// Pendant les premières étapes du tutoriel, le chrono attend le joueur.
    private var tutorialHoldsBuild: Bool {
        guard let tutorial else { return false }
        return (tutorial == .rotate || tutorial == .place || tutorial == .finishBuild) && piecesLeft > 0
    }

    var tutorialHoldsSiege: Bool {
        tutorial == .selectCannon || tutorial == .aim || tutorial == .fire
    }

    init(mode: GameMode, store: ProgressStore, saved: SavedGame? = nil) {
        self.mode = mode
        self.store = store
        level = mode.level
        land = level.island.landCells()
        upgrades = UpgradeLevels(permanent: store.data.upgrades, run: [:])
        if case .daily = mode {
            rng = SeededRNG(seed: level.seed)
        } else {
            rng = SeededRNG(seed: level.seed ^ UInt64(Date().timeIntervalSince1970 * 1000))
        }
        cannons = level.cannons.enumerated().map { Cannon(id: $0.offset, cell: $0.element) }
        for cell in level.validOutposts(land: land) {
            cannons.append(Cannon(id: cannons.count, cell: cell, outpost: true, armed: false))
        }

        if mode.isMultiplayer {
            net.onMessage = { [weak self] message in self?.receive(message) }
            net.onDisconnect = { [weak self] in self?.receive(.leave) }
        }
        if let saved {
            restore(saved)
        } else {
            walls = level.initialWalls(hp: upgrades.wallMaxHP, land: land)
            openingQueue = level.openingPieces
            if isTutorialRun { tutorial = .rotate }
            beginBuild(isRepair: false)
        }
    }

    // MARK: Sauvegarde

    private func restore(_ saved: SavedGame) {
        walls = saved.walls
        waveIndex = saved.waveIndex
        crystalHP = saved.crystalHP
        score = saved.score
        runUpgrades = saved.runUpgrades
        enemiesDestroyed = saved.enemiesDestroyed
        enemiesSpawned = saved.enemiesSpawned
        wavesCleared = saved.wavesCleared
        refreshUpgrades()
        if let live = saved.live, saved.phase != .finished {
            restoreExact(live, phase: saved.phase)
            return
        }
        switch saved.phase {
        case .siege: recomputeTerritory(); beginSiege()
        case .repair: beginBuild(isRepair: true)
        case .upgradeChoice: recomputeTerritory(); offerUpgrades()
        default: beginBuild(isRepair: false)
        }
    }

    private func restoreExact(_ live: LiveState, phase savedPhase: GamePhase) {
        if live.cannons.count == cannons.count { cannons = live.cannons }
        timeRemaining = live.timeRemaining
        clock = live.clock
        siegeClock = live.siegeClock
        shieldTime = live.shieldTime
        enemies = live.enemies
        projectiles = live.projectiles
        pendingSpawns = live.pendingSpawns
        windBase = live.windBase
        rng = live.rng
        nextID = live.nextID
        currentPiece = live.currentPiece
        nextPiece = live.nextPiece
        piecesLeft = live.piecesLeft
        repairCharges = live.repairCharges
        openingQueue = live.opening
        phase = savedPhase
        recomputeTerritory()
        if savedPhase == .upgradeChoice {
            upgradeChoices = live.upgradeChoices
        } else {
            selectedCannon = live.selectedCannon
            target = live.target
            hasTarget = live.target != nil
            // La partie reprend en pause : le joueur relance quand il est prêt.
            paused = true
        }
        audio.setTheme(savedPhase == .siege ? .siege : .calm)
        // L'affichage doit être juste dès l'écran de pause, avant la première image de jeu.
        updateWind()
        if savedPhase == .siege {
            publishSiege()
            publishAim()
        }
        publishSeconds()
        publishCannons()
    }

    func saveSnapshot() {
        // Une partie à deux ne se reprend pas : l'autre joueur, lui, ne s'est pas arrêté.
        guard phase != .finished, !mode.isMultiplayer else { return }
        let live = LiveState(
            timeRemaining: timeRemaining, clock: clock, siegeClock: siegeClock, shieldTime: shieldTime,
            cannons: cannons, enemies: enemies, projectiles: projectiles, pendingSpawns: pendingSpawns,
            windBase: windBase, rng: rng, nextID: nextID, currentPiece: currentPiece, nextPiece: nextPiece,
            piecesLeft: piecesLeft, repairCharges: repairCharges, target: target,
            selectedCannon: selectedCannon, opening: openingQueue, upgradeChoices: upgradeChoices
        )
        store.data.savedGame = SavedGame(
            mode: mode, phase: phase, waveIndex: waveIndex, walls: walls,
            crystalHP: crystalHP, score: score, runUpgrades: runUpgrades,
            enemiesDestroyed: enemiesDestroyed, enemiesSpawned: enemiesSpawned, wavesCleared: wavesCleared,
            live: live
        )
    }

    func refreshUpgrades() {
        upgrades = UpgradeLevels(permanent: store.data.upgrades, run: runUpgrades)
    }

    // MARK: Boucle principale

    func update(_ dt: Double) {
        // À deux, le temps ne s'arrête pas : la pause n'affiche que le menu.
        guard !paused || mode.isMultiplayer, phase != .finished else { return }
        if mode.isMultiplayer {
            statusTimer -= dt
            if statusTimer <= 0 {
                statusTimer = 1
                net.send(.status(crystal: crystalHP, score: score))
            }
            if phase == .upgradeChoice {
                // Choix limité à 8 secondes pour ne pas faire attendre l'autre joueur.
                choiceTimer -= dt
                if choiceTimer <= 0, let choice = upgradeChoices.first { chooseUpgrade(choice) }
            }
        }
        guard phase != .upgradeChoice else { return }
        clock += dt
        updateWind()
        switch phase {
        case .build, .repair:
            if !tutorialHoldsBuild { timeRemaining -= dt }
            publishSeconds()
            if timeRemaining <= 0 { finishBuilding() }
        case .siege:
            updateSiege(dt)
        default:
            break
        }
    }

    func publishSeconds() {
        let value = max(0, Int(ceil(timeRemaining)))
        if value != secondsLeft { secondsLeft = value }
    }

    /// Le vent oscille autour d'une direction de base : rafales et légères sautes d'orientation.
    private func updateWind() {
        let gust = 1 + 0.35 * sin(clock * 0.7)
        let swing = 0.3 * sin(clock * 0.43)
        let c = cos(swing), s = sin(swing)
        wind = CGVector(
            dx: (windBase.dx * c - windBase.dy * s) * gust,
            dy: (windBase.dx * s + windBase.dy * c) * gust
        )
        let strength = Int((hypot(wind.dx, wind.dy) * 10).rounded())
        if strength != windStrength { windStrength = strength }
        let angle = (atan2(wind.dy, wind.dx) / (.pi / 18)).rounded() * (.pi / 18)
        if abs(angle - windAngle) > 0.001 { windAngle = angle }
    }

    func showBanner(_ title: String, _ subtitle: String) {
        bannerCount += 1
        banner = PhaseBanner(id: bannerCount, title: title, subtitle: subtitle)
    }

    // MARK: Construction et réparation

    func beginBuild(isRepair: Bool) {
        phase = isRepair ? .repair : .build
        timeRemaining = (isRepair ? level.repairTime : level.buildTime) + upgrades.bonusTime
        piecesLeft = level.reserve + upgrades.bonusPieces + (isRepair ? 0 : 2)
        repairCharges = isRepair ? upgrades.repairCharges : 0
        tool = .piece
        undoStack = []
        canUndo = false
        enemies = []
        projectiles = []
        target = nil
        hasTarget = false
        canFire = false
        shieldActive = false
        if isRepair {
            for i in cannons.indices { cannons[i].hp = Cannon.maxHP }
            if tutorial != nil { tutorial = .repair }
        }
        currentPiece = drawPiece()
        nextPiece = drawPiece()
        recomputeTerritory()
        for cannon in cannons where cannon.outpost && !territory.contains(cannon.cell) {
            events.append(.text(L("Entoure ce canon"), cannon.cell.center + CGPoint(x: 0, y: 0.8), .neutral))
        }
        audio.setTheme(.calm)
        publishSeconds()
        publishCannons()
        if isRepair {
            showBanner(L("Réparation"), L("Rebouche les brèches avant la prochaine vague"))
        } else {
            showBanner(L("Construction"), L("Ferme l’enceinte autour du cristal"))
        }
        saveSnapshot()
    }

    private func drawPiece() -> Piece {
        if !openingQueue.isEmpty {
            return Piece(shape: openingQueue.removeFirst())
        }
        return Piece.random(tier: level.pieceTier, favorSmall: phase == .repair, using: &rng)
    }

    private func isFree(_ cell: Cell) -> Bool {
        land.contains(cell) && walls[cell] == nil && cell != level.crystal
            && !cannons.contains(where: { $0.cell == cell })
    }

    /// Emplacement retenu pour la pièce active : centrée sur la case touchée si possible,
    /// sinon la première position valide qui recouvre cette case.
    func footprint(at anchor: Cell) -> (cells: [Cell], valid: Bool) {
        let centered = currentPiece.placed(at: anchor)
        guard isBuilding, piecesLeft > 0 else { return (centered, false) }
        if centered.allSatisfy(isFree) { return (centered, true) }
        for option in currentPiece.alignments(on: anchor) where option.allSatisfy(isFree) {
            return (option, true)
        }
        return (centered, false)
    }

    @discardableResult
    func place(at anchor: Cell) -> Bool {
        guard isBuilding, !paused else { return false }
        let spot = footprint(at: anchor)
        guard spot.valid else {
            events.append(.invalid(spot.cells))
            audio.play(.invalid)
            Haptics.error()
            return false
        }
        pushUndo()
        for cell in spot.cells { walls[cell] = upgrades.wallMaxHP }
        piecesLeft -= 1
        currentPiece = nextPiece
        nextPiece = drawPiece()
        let wasEnclosed = enclosed
        recomputeTerritory()
        events.append(.wallsPlaced(spot.cells))
        audio.play(.place)
        Haptics.light()
        if enclosed && !wasEnclosed {
            events.append(.text(L("Enceinte fermée !"), level.crystal.center + CGPoint(x: 0, y: 1.2), .good))
            audio.play(.upgrade, volume: 0.7)
            Haptics.success()
        }
        if tutorial == .rotate || tutorial == .place {
            tutorial = enclosed ? .finishBuild : .place
        }
        return true
    }

    @discardableResult
    func hammer(at cell: Cell) -> Bool {
        guard isBuilding, !paused, repairCharges > 0,
              let hp = walls[cell], hp < upgrades.wallMaxHP else {
            audio.play(.invalid)
            return false
        }
        pushUndo()
        walls[cell] = upgrades.wallMaxHP
        repairCharges -= 1
        wallsVersion += 1
        events.append(.wallRepaired(cell))
        audio.play(.repair)
        Haptics.light()
        if repairCharges == 0 { tool = .piece }
        return true
    }

    func rotate() {
        guard isBuilding else { return }
        currentPiece = currentPiece.rotated()
        audio.play(.rotate)
        if tutorial == .rotate { tutorial = .place }
    }

    func swapPieces() {
        guard isBuilding else { return }
        swap(&currentPiece, &nextPiece)
        audio.play(.rotate)
    }

    private func pushUndo() {
        undoStack.append(BuildSnapshot(
            walls: walls, current: currentPiece, next: nextPiece, piecesLeft: piecesLeft,
            repairCharges: repairCharges, rng: rng, opening: openingQueue
        ))
        canUndo = true
    }

    func undo() {
        guard isBuilding, let snapshot = undoStack.popLast() else { return }
        walls = snapshot.walls
        currentPiece = snapshot.current
        nextPiece = snapshot.next
        piecesLeft = snapshot.piecesLeft
        repairCharges = snapshot.repairCharges
        rng = snapshot.rng
        openingQueue = snapshot.opening
        canUndo = !undoStack.isEmpty
        recomputeTerritory()
        audio.play(.tap)
    }

    /// Une zone est fermée si aucune case libre ne la relie au bord de l'île.
    /// La propagation se fait en 4 directions : deux murs en diagonale suffisent donc à fermer.
    func enclosedRegion(from start: Cell) -> Set<Cell>? {
        var seen: Set<Cell> = [start]
        var queue = [start]
        while let cell = queue.popLast() {
            for neighbor in cell.neighbors4 {
                if walls[neighbor] != nil || seen.contains(neighbor) { continue }
                if !land.contains(neighbor) { return nil }
                seen.insert(neighbor)
                queue.append(neighbor)
            }
        }
        return seen
    }

    /// Le territoire réunit l'enceinte du cristal et les annexes fermées autour des canons avancés.
    func recomputeTerritory() {
        let main = enclosedRegion(from: level.crystal)
        var all = main ?? []
        for cannon in cannons where cannon.outpost && !all.contains(cannon.cell) {
            if let annex = enclosedRegion(from: cannon.cell) { all.formUnion(annex) }
        }
        territory = all
        let closed = main != nil
        if enclosed != closed { enclosed = closed }
        wallsVersion += 1
    }

    func finishBuilding() {
        guard isBuilding else { return }
        undoStack = []
        canUndo = false
        if enclosed {
            let bonus = territory.count * 5
            score += bonus
            events.append(.text(L("Territoire +%lld", bonus), level.crystal.center + CGPoint(x: 0, y: 1.2), .good))
        } else {
            events.append(.text(L("Cristal exposé !"), level.crystal.center + CGPoint(x: 0, y: 1.2), .bad))
            damageCrystal(20, ignoreShield: true)
            if crystalHP <= 0 {
                finish(victory: false)
                return
            }
        }
        beginSiege()
    }

    // MARK: Améliorations entre les vagues

    func offerUpgrades() {
        var pool = UpgradeKind.allCases.filter { upgrades[$0] < UpgradeKind.maxTotal }
        var picks: [UpgradeKind] = []
        while picks.count < 3, !pool.isEmpty {
            picks.append(pool.remove(at: rng.int(pool.count)))
        }
        guard !picks.isEmpty else {
            beginBuild(isRepair: true)
            return
        }
        upgradeChoices = picks
        choiceTimer = 8
        phase = .upgradeChoice
        audio.setTheme(.calm)
        saveSnapshot()
    }

    func chooseUpgrade(_ kind: UpgradeKind) {
        guard phase == .upgradeChoice else { return }
        runUpgrades[kind, default: 0] += 1
        refreshUpgrades()
        if kind == .reinforcedWall {
            for cell in walls.keys { walls[cell] = min((walls[cell] ?? 0) + 1, upgrades.wallMaxHP) }
        }
        upgradeChoices = []
        audio.play(.upgrade)
        Haptics.success()
        beginBuild(isRepair: true)
    }

    // MARK: Fin de partie

    func finish(victory: Bool) {
        guard result == nil else { return }
        phase = .finished
        waitingForPartner = false
        if mode.isMultiplayer && !victory && crystalHP <= 0 { net.send(.defeated) }
        projectiles = []
        if victory { score += crystalHP * 10 }

        var stars = 0
        if victory {
            stars = 1
            if crystalHP >= 50 { stars = 2 }
            let ratio = enemiesSpawned == 0 ? 1 : Double(enemiesDestroyed) / Double(enemiesSpawned)
            if crystalHP >= 80 && ratio >= 0.75 { stars = 3 }
        }

        var data = store.data
        var previousBest = 0
        var shards = 0
        switch mode {
        case .campaign(let index):
            previousBest = data.bestScores[index] ?? 0
            shards = victory ? 20 * stars + score / 200 : score / 400
            if victory {
                data.stars[index] = max(data.stars[index] ?? 0, stars)
                data.bestScores[index] = max(previousBest, score)
                data.unlocked = min(max(data.unlocked, index + 2), LevelCatalog.campaign.count)
                if index == 0 { data.tutorialDone = true }
            }
        case .survival:
            previousBest = data.survivalBest
            shards = score / 150
            data.survivalBest = max(previousBest, score)
        case .daily(let key):
            previousBest = data.dailyBest[key] ?? 0
            shards = score / 150
            data.dailyBest = [key: max(previousBest, score)]
        case .duel, .alliance:
            stars = 0
            shards = score / 200 + (victory ? 30 : 0)
        }
        data.shards += shards
        data.savedGame = nil
        store.data = data
        audio.setTheme(.calm)
        switch mode {
        case .survival: GameCenter.shared.submit(score, to: GameCenter.survivalBoard)
        case .daily: GameCenter.shared.submit(score, to: GameCenter.dailyBoard)
        case .campaign, .duel, .alliance: break
        }

        let isDaily: Bool = { if case .daily = mode { return true } else { return false } }()
        let countsAsBest = !mode.isMultiplayer && (mode == .survival || victory || isDaily)
        result = GameResult(
            victory: victory, score: score, stars: stars, shards: shards,
            enemiesDestroyed: enemiesDestroyed, wavesCleared: wavesCleared,
            crystalPercent: max(0, crystalHP * 100 / GameSession.crystalMaxHP),
            best: max(previousBest, countsAsBest ? score : previousBest),
            isBest: countsAsBest && score > previousBest && score > 0
        )
        audio.play(victory ? .victory : .defeat)
        if victory { Haptics.success() } else { Haptics.error() }
    }

    // MARK: Deux joueurs

    func receive(_ message: NetMessage) {
        guard mode.isMultiplayer, result == nil else { return }
        switch message {
        case .status(let crystal, _):
            if crystal != partnerCrystal { partnerCrystal = crystal }
        case .attack(let kind):
            // Chaque engin détruit par l'adversaire vient grossir nos propres vagues.
            if incomingAttacks.count < 6 { incomingAttacks.append(kind) }
        case .support:
            shieldTime = max(shieldTime, 6)
            let maxHP = upgrades.wallMaxHP
            for cell in walls.filter({ $0.value < maxHP }).sorted(by: { $0.value < $1.value }).prefix(2).map({ $0.key }) {
                walls[cell] = maxHP
                events.append(.wallRepaired(cell))
            }
            wallsVersion += 1
            events.append(.text(L("Renfort allié !"), level.crystal.center + CGPoint(x: 0, y: 1.2), .good))
            audio.play(.upgrade)
        case .defeated:
            partnerCrystal = 0
            if case .duel = mode { finish(victory: true) } else { finish(victory: false) }
        case .cleared:
            partnerCleared = true
            if waitingForPartner { finish(victory: true) }
        case .leave:
            // En duel, l'abandon vaut victoire. En alliance, on termine seul.
            if case .duel = mode {
                finish(victory: true)
            } else {
                partnerCleared = true
                if waitingForPartner { finish(victory: true) }
            }
        case .start:
            break
        }
    }

    /// Alliance : envoie à l'allié un bouclier de 6 secondes et la réparation de deux murs.
    func sendSupport() {
        guard supportCharges > 0, result == nil else { return }
        supportCharges -= 1
        net.send(.support)
        events.append(.text(L("Renfort envoyé"), level.crystal.center + CGPoint(x: 0, y: 1.2), .good))
        audio.play(.upgrade)
        Haptics.success()
    }
}
