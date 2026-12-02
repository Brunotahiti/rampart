import CoreGraphics
import Foundation

enum GamePhase: String, Codable {
    case build, siege, repair, upgradeChoice, finished
}

enum BuildTool {
    case piece, hammer
}

enum TutorialStep {
    case rotate, place, finishBuild, selectCannon, aim, fire, freeFire, castle, repair

    var text: String {
        switch self {
        case .rotate: return L("Voici ta pièce de rempart. Touche « Pivoter » pour la tourner.")
        case .place: return L("Touche la brèche à droite du rempart pour y poser la pièce et fermer l’enceinte.")
        case .finishBuild: return L("Enceinte fermée, le cristal est protégé ! Touche « Terminer » pour lancer le siège.")
        case .selectCannon: return L("Une catapulte approche. Touche l’un de tes canons pour le sélectionner.")
        case .aim: return L("Touche la catapulte ennemie : la courbe en pointillés montre où tombera ton tir.")
        case .fire: return L("Touche « FEU » pour tirer !")
        case .freeFire: return L("Continue : détruis la catapulte avant qu’elle n’ouvre une brèche.")
        case .castle: return L("À présent, le château d’en face : perce son rempart, puis tire sur le donjon pour le raser.")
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

/// État diffusé par l'hôte en citadelle commune, une dizaine de fois par seconde.
struct SharedState: Codable {
    var phase: GamePhase
    var timeRemaining: Double
    var waveIndex: Int
    var crystalHP: Int
    var score: Int
    var walls: [Cell: Int]
    var cannons: [Cannon]
    var enemies: [Enemy]
    var projectiles: [Projectile]
    var wind: CGVector
    var shieldTime: Double
    var levels: [UpgradeKind: Int]
    var events: [GameEvent]
    var pending: Int
    var destroyed: Int
    var spawned: Int
    var wavesCleared: Int
    var castle: CastleSave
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
    // Château ennemi
    @Published var keepHP = 0
    @Published var keepMaxHP = 1
    @Published var castleEnclosed = true
    @Published var keepGuarded = false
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

    // Château ennemi : la scène le redessine quand `castleSerial` change.
    var castle: EnemyCastle
    var castleSerial = 0
    var castleNumber = 0
    var enemyWalls: [Cell: Int] = [:]
    var enemyWallsVersion = 0
    var keepTimer = 0.0
    var castleFell = false
    var castleHintShown = false
    var castleRepairsLeft = 0
    var castleRepairTimer = 0.0
    var castleRepairAnnounced = false
    /// Tirage du décor en survie, conservé pour reprendre la même partie.
    let variant: UInt64

    /// En campagne, on ne gagne qu'en rasant le château d'en face.
    var razeToWin: Bool {
        if case .campaign = mode { return true }
        return false
    }

    let tuning: Tuning
    var bossesDestroyed = 0
    var remotePending = 0
    private var snapshotTimer = 0.0
    private var netEvents: [GameEvent] = []

    /// Citadelle commune : l'hôte simule, l'invité affiche et envoie ses actions.
    var isReplica: Bool { mode.isShared && !net.isHost }
    var isSharedHost: Bool { mode.isShared && net.isHost }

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

    /// `seed` remplace l'horloge dans le tirage de la partie : seul `BalanceBot` s'en sert, pour
    /// que deux mesures du même code donnent exactement les mêmes chiffres.
    init(mode: GameMode, store: ProgressStore, saved: SavedGame? = nil, seed: UInt64? = nil) {
        self.mode = mode
        self.store = store
        let draw = saved?.variant ?? UInt64.random(in: 1...UInt64.max)
        variant = draw
        level = mode == .survival ? LevelCatalog.survivalRun(variant: draw) : mode.level
        land = level.island.landCells()
        castle = EnemyCastle(spec: level.castleSpec(number: 0))
        upgrades = UpgradeLevels(permanent: store.data.upgrades, run: [:])
        // La difficulté choisie ne s'applique qu'en solo ; le défi du jour et les parties à deux
        // restent en normal pour que tout le monde joue la même chose.
        var usesDifficulty = !mode.isMultiplayer
        if case .daily = mode { usesDifficulty = false }
        tuning = usesDifficulty ? Tuning.level(store.data.settings.difficulty ?? 1) : .normal
        if case .daily = mode {
            rng = SeededRNG(seed: level.seed)
        } else {
            rng = SeededRNG(seed: level.seed ^ (seed ?? UInt64(Date().timeIntervalSince1970 * 1000)))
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
            raiseCastle(number: 0)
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
        if let state = saved.castle {
            apply(state)
        } else {
            raiseCastle(number: 0)
        }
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
            live: live, castle: castleState, variant: variant
        )
    }

    // MARK: Château ennemi

    var castleState: CastleSave {
        CastleSave(spec: castle.spec, number: castleNumber, walls: enemyWalls,
                   keepHP: keepHP, keepMax: keepMaxHP, keepTimer: keepTimer)
    }

    func apply(_ state: CastleSave) {
        if state.spec != castle.spec || castleSerial == 0 {
            castle = EnemyCastle(spec: state.spec)
            castleSerial += 1
        }
        castleNumber = state.number
        enemyWalls = state.walls
        keepTimer = state.keepTimer
        if keepMaxHP != state.keepMax { keepMaxHP = state.keepMax }
        if keepHP != state.keepHP { keepHP = state.keepHP }
        recomputeCastle()
    }

    /// Dresse le château numéro `number` : île, rempart intact et donjon à pleine résistance.
    func raiseCastle(number: Int) {
        castleNumber = number
        castle = EnemyCastle(spec: level.castleSpec(number: number))
        castleSerial += 1
        enemyWalls = [:]
        for cell in castle.walls { enemyWalls[cell] = level.castleWallHP }
        keepMaxHP = level.keepHP + 8 * number
        #if DEBUG
        // `-debugKeep <n>` : résistance imposée, pour mesurer ce qu'un joueur inflige au donjon.
        let arguments = ProcessInfo.processInfo.arguments
        if let index = arguments.firstIndex(of: "-debugKeep"), arguments.indices.contains(index + 1),
           let forced = Int(arguments[index + 1]) {
            keepMaxHP = forced
        }
        #endif
        keepHP = keepMaxHP
        keepTimer = level.keepInterval / 2
        castleFell = false
        recomputeCastle()
    }

    func recomputeCastle() {
        let closed = keepHP > 0 && GameSession.region(from: castle.keep, walls: enemyWalls, land: castle.land) != nil
        if castleEnclosed != closed { castleEnclosed = closed }
        enemyWallsVersion += 1
    }

    /// L'ennemi répare en même temps que le joueur : pendant la phase de réparation, il rebâtit
    /// ses murs un par un, sous ses yeux — d'abord les brèches, puis les fissures.
    @discardableResult
    func repairOneCastleWall() -> Bool {
        guard keepHP > 0, castleRepairsLeft > 0 else { return false }
        let full = level.castleWallHP
        guard let cell = castle.walls.first(where: { enemyWalls[$0] == nil })
                ?? castle.walls.first(where: { (enemyWalls[$0] ?? full) < full }) else {
            castleRepairsLeft = 0
            return false
        }
        enemyWalls[cell] = full
        castleRepairsLeft -= 1
        events.append(.enemyWallRepaired(cell))
        if !castleRepairAnnounced {
            castleRepairAnnounced = true
            events.append(.text(L("L’ennemi répare son rempart"), castle.keep.center + CGPoint(x: 0, y: 1.6), .bad))
        }
        recomputeCastle()
        return true
    }

    /// Ce que l'ennemi n'a pas eu le temps de réparer l'est au début du siège : écourter sa
    /// propre réparation ne prive pas l'adversaire de la sienne.
    func repairCastle() {
        while repairOneCastleWall() {}
    }

    /// Un Colosse en vie, ou encore attendu dans le niveau, rend le donjon intouchable.
    var colossusGuards: Bool {
        if enemies.contains(where: { $0.kind == .colossus }) { return true }
        if pendingSpawns.contains(where: { $0.kind == .colossus }) { return true }
        guard !level.endless, waveIndex < level.waves.count else { return false }
        let later = phase == .siege ? waveIndex + 1 : waveIndex
        guard later < level.waves.count else { return false }
        return level.waves[later...].contains { $0.spawns.contains { $0.kind == .colossus } }
    }

    /// Point à viser pour abîmer le château : un mur tant que l'enceinte tient, puis le donjon.
    func castleAimPoint() -> CGPoint? {
        guard keepHP > 0, !keepGuarded else { return nil }
        if castleEnclosed, let wall = castle.weakestWall(in: enemyWalls) { return wall.center }
        return castle.keep.center
    }

    func refreshUpgrades() {
        upgrades = UpgradeLevels(permanent: store.data.upgrades, run: runUpgrades)
    }

    // MARK: Boucle principale

    func update(_ dt: Double) {
        if isReplica {
            replicaTick(dt)
            return
        }
        // À deux, le temps ne s'arrête pas : la pause n'affiche que le menu.
        guard !paused || mode.isMultiplayer, phase != .finished else { return }
        if mode.isMultiplayer {
            if isSharedHost {
                snapshotTimer -= dt
                if snapshotTimer <= 0 {
                    snapshotTimer = 0.1
                    sendSnapshot()
                }
            }
            statusTimer -= dt
            if statusTimer <= 0, !mode.isShared {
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
            if phase == .repair, castleRepairsLeft > 0 {
                castleRepairTimer -= dt
                if castleRepairTimer <= 0 {
                    castleRepairTimer = 3
                    repairOneCastleWall()
                }
            }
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
        let swing = 0.3 * sin(clock * 0.43) + level.windTurn * clock
        let c = cos(swing), s = sin(swing)
        wind = CGVector(
            dx: (windBase.dx * c - windBase.dy * s) * gust,
            dy: (windBase.dx * s + windBase.dy * c) * gust
        )
        publishWind()
    }

    func publishWind() {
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
        timeRemaining = max(8, (isRepair ? level.repairTime : level.buildTime) + upgrades.bonusTime + tuning.buildBonus)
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
            castleRepairsLeft = level.castleRepair
            castleRepairTimer = 2.5
            castleRepairAnnounced = false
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

    func isFree(_ cell: Cell) -> Bool {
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
        if isReplica {
            // L'invité affiche sa pose tout de suite ; l'hôte la confirme à l'instantané suivant.
            net.send(.place(spot.cells))
        } else if !mode.isShared {
            pushUndo()
        }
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
        if isReplica {
            net.send(.hammer(cell))
        } else if !mode.isShared {
            pushUndo()
        }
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
        GameSession.region(from: start, walls: walls, land: land)
    }

    static func region(from start: Cell, walls: [Cell: Int], land: Set<Cell>) -> Set<Cell>? {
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
        guard isBuilding, !isReplica else { return }
        undoStack = []
        canUndo = false
        if enclosed {
            let bonus = territory.count * 5
            score += bonus
            events.append(.text(L("Territoire +%lld", bonus), level.crystal.center + CGPoint(x: 0, y: 1.2), .good))
        } else {
            events.append(.text(Quips.crystalExposed, level.crystal.center + CGPoint(x: 0, y: 1.2), .bad))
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
        guard phase == .upgradeChoice, !isReplica else { return }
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
        // La partie est finie : plus aucune consigne du tutoriel ne doit rester à l'écran.
        tutorial = nil
        waitingForPartner = false
        if mode.isMultiplayer && !mode.isShared && !victory && crystalHP <= 0 { net.send(.defeated) }
        projectiles = []
        if !isReplica {
            if victory { score += crystalHP * 10 }
            score = Int(Double(score) * tuning.score)
        }
        if isSharedHost { net.send(.result(victory, score)) }

        var stars = 0
        if victory {
            stars = 1
            if crystalHP >= 50 { stars = 2 }
            // Trois étoiles : cristal presque intact et château rasé sans assaut final.
            let onTime = totalWaves.map { waveIndex < $0 } ?? true
            if crystalHP >= 80 && onTime { stars = 3 }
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
            // Série de jours : un bonus croissant la première fois qu'on joue le défi du jour.
            if data.lastDailyKey != key {
                let yesterday = LevelCatalog.todayKey(Date().addingTimeInterval(-86_400))
                let streak = data.lastDailyKey == yesterday ? (data.dailyStreak ?? 0) + 1 : 1
                data.dailyStreak = streak
                data.lastDailyKey = key
                shards += 10 * min(streak, 7)
            }
        case .duel, .alliance, .shared:
            stars = 0
            shards = score / 200 + (victory ? 30 : 0)
        }
        data.shards += shards
        data.savedGame = nil
        var stats = data.stats ?? PlayerStats()
        stats.enemies += enemiesDestroyed
        stats.bosses += bossesDestroyed
        if victory {
            if case .campaign = mode {
                stats.wins += 1
                if crystalHP >= GameSession.crystalMaxHP { stats.flawless += 1 }
            }
            if mode.isMultiplayer { stats.duoWins += 1 }
        }
        if mode == .survival { stats.survivalWaves = max(stats.survivalWaves, wavesCleared) }
        data.stats = stats
        store.awardAchievements(in: &data)
        store.data = data
        audio.setTheme(.calm)
        switch mode {
        case .survival: GameCenter.shared.submit(score, to: GameCenter.survivalBoard)
        case .daily: GameCenter.shared.submit(score, to: GameCenter.dailyBoard)
        case .campaign, .duel, .alliance, .shared: break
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
        // Les Bricolos chantent leur victoire, ou sanglotent.
        Voice.play(victory ? .bricoloSong : .bricoloSob)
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
        case .leave where mode.isShared:
            // L'invité ne peut pas continuer sans l'hôte ; l'hôte, lui, termine seul.
            if isReplica { finish(victory: false) }
        case .snapshot(let data):
            if isReplica, let state = try? JSONDecoder().decode(SharedState.self, from: data) { apply(state) }
        case .place(let cells):
            guard isSharedHost, isBuilding, cells.allSatisfy(isFree) else { break }
            for cell in cells { walls[cell] = upgrades.wallMaxHP }
            recomputeTerritory()
            events.append(.wallsPlaced(cells))
            audio.play(.place)
        case .hammer(let cell):
            guard isSharedHost, isBuilding, walls[cell] != nil else { break }
            walls[cell] = upgrades.wallMaxHP
            wallsVersion += 1
            events.append(.wallRepaired(cell))
            audio.play(.repair)
        case .fire(let id, let aim):
            guard isSharedHost, phase == .siege, let index = cannons.firstIndex(where: { $0.id == id }),
                  cannons[index].isUsable, cannons[index].cooldown <= 0.3 else { break }
            launchShell(from: index, aim: aim)
        case .result(let victory, let finalScore):
            if isReplica {
                score = finalScore
                finish(victory: victory)
            }
        case .rematch:
            break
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

    // MARK: Citadelle commune

    /// La scène retire les événements à chaque image ; l'hôte en garde copie pour l'invité.
    func takeEvents() -> [GameEvent] {
        let taken = events
        events.removeAll()
        if isSharedHost { netEvents.append(contentsOf: taken) }
        return taken
    }

    private func sendSnapshot() {
        let state = SharedState(
            phase: phase, timeRemaining: timeRemaining, waveIndex: waveIndex, crystalHP: crystalHP,
            score: score, walls: walls, cannons: cannons, enemies: enemies, projectiles: projectiles,
            wind: wind, shieldTime: shieldTime, levels: upgrades.all, events: netEvents,
            pending: pendingSpawns.count, destroyed: enemiesDestroyed, spawned: enemiesSpawned,
            wavesCleared: wavesCleared, castle: castleState
        )
        netEvents.removeAll()
        if let data = try? JSONEncoder().encode(state) { net.send(.snapshot(data)) }
    }

    private func apply(_ state: SharedState) {
        guard result == nil else { return }
        let previous = phase
        walls = state.walls
        if state.cannons.count == cannons.count { cannons = state.cannons }
        enemies = state.enemies
        projectiles = state.projectiles
        wind = state.wind
        shieldTime = state.shieldTime
        timeRemaining = state.timeRemaining
        upgrades = UpgradeLevels(levels: state.levels)
        remotePending = state.pending
        enemiesDestroyed = state.destroyed
        enemiesSpawned = state.spawned
        wavesCleared = state.wavesCleared
        apply(state.castle)
        if waveIndex != state.waveIndex { waveIndex = state.waveIndex }
        if crystalHP != state.crystalHP { crystalHP = state.crystalHP }
        if score != state.score { score = state.score }
        recomputeTerritory()
        for event in state.events {
            events.append(event)
            playSound(for: event)
        }
        if state.phase != previous {
            phase = state.phase
            replicaEntered(state.phase)
        }
        if let id = selectedCannon, cannons.first(where: { $0.id == id })?.isUsable != true {
            selectedCannon = cannons.first(where: { $0.isUsable })?.id
        }
        publishWind()
        publishSeconds()
        publishSiege()
    }

    private func replicaEntered(_ new: GamePhase) {
        switch new {
        case .build, .repair:
            // Chaque joueur dispose de sa propre réserve de pièces et de ses coups de marteau.
            piecesLeft = level.reserve + (new == .build ? 2 : 0)
            repairCharges = new == .repair ? 3 : 0
            tool = .piece
            currentPiece = Piece.random(tier: level.pieceTier, favorSmall: new == .repair, using: &rng)
            nextPiece = Piece.random(tier: level.pieceTier, favorSmall: new == .repair, using: &rng)
            target = nil
            hasTarget = false
            audio.setTheme(.calm)
            showBanner(new == .repair ? L("Réparation") : L("Construction"), L("Ferme l’enceinte autour du cristal"))
        case .siege:
            selectedCannon = cannons.first(where: { $0.isUsable })?.id
            audio.setTheme(.siege)
            showBanner(L("Siège"), L("Défends ton cristal, rase le château !"))
        default:
            audio.setTheme(.calm)
        }
    }

    /// L'invité ne simule rien : il fait seulement avancer ce qui doit rester fluide
    /// entre deux instantanés de l'hôte.
    private func replicaTick(_ dt: Double) {
        guard result == nil else { return }
        clock += dt
        if phase == .build || phase == .siege || phase == .repair {
            timeRemaining = max(0, timeRemaining - dt)
        }
        for i in projectiles.indices {
            projectiles[i].elapsed = min(projectiles[i].duration, projectiles[i].elapsed + dt)
        }
        for i in cannons.indices {
            cannons[i].cooldown = max(0, cannons[i].cooldown - dt)
        }
        publishSeconds()
        if phase == .siege { publishSiege() }
    }

    private func playSound(for event: GameEvent) {
        switch event {
        case .wallsPlaced: audio.play(.place)
        case .wallHit: audio.play(.impact, volume: 0.7)
        case .wallDestroyed: audio.play(.wallBreak)
        case .wallRepaired: audio.play(.repair)
        case .cannonFired: audio.play(.fire)
        case .explosion: audio.play(.impact, volume: 0.5)
        case .enemyDestroyed: audio.play(.enemyDown)
        case .crystalHit: audio.play(.crystalHit)
        case .shieldHit, .keepShield: audio.play(.shield)
        case .enemyWallHit, .keepHit: audio.play(.impact, volume: 0.8)
        case .enemyWallDestroyed: audio.play(.wallBreak)
        case .keepDestroyed: audio.play(.enemyDown)
        default: break
        }
    }
}
