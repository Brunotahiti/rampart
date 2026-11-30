import Foundation

/// Données des niveaux, séparées du rendu.
enum LevelCatalog {
    private static let plateau = IslandShape(rx: 6.6, ry: 4.7, phase: 1.7)
    private static let chasm = IslandShape(phase: 2.3, holes: [Cell(11, 5), Cell(11, 6), Cell(6, 9), Cell(5, 1), Cell(1, 6)])
    private static let crescent = IslandShape(phase: 3.1, holes: [Cell(0, 4), Cell(0, 5), Cell(0, 6), Cell(1, 5), Cell(12, 3), Cell(12, 7)])
    private static let citadel = IslandShape(rx: 6.8, ry: 5.9, phase: 0.9)
    private static let islands = [IslandShape(), plateau, chasm, crescent]

    private static let twoCannons = [Cell(8, 6), Cell(8, 4)]
    private static let threeCannons = [Cell(8, 6), Cell(8, 4), Cell(4, 5)]

    private static func wave(_ duration: Double, _ spawns: SpawnSpec...) -> WaveDefinition {
        WaveDefinition(duration: duration, spawns: spawns)
    }

    static let campaign: [LevelDefinition] = [
        LevelDefinition(
            name: L("Premier rempart"),
            objective: L("Ferme l’enceinte et repousse 2 vagues."),
            lesson: L("Construction et tir"),
            difficulty: 1, theme: SkyTheme.all[1],
            gapCells: [Cell(9, 5), Cell(9, 4)], cannons: twoCannons,
            buildTime: 40, repairTime: 30, pieceTier: 0, reserve: 6, wind: 0,
            waves: [
                wave(35, .cat(0)),
                wave(38, .cat(0), .cat(2, at: 6))
            ],
            seed: 101, openingPieces: [.duo, .bar3, .dot]
        ),
        LevelDefinition(
            name: L("Les maçons du ciel"),
            objective: L("Répare tes murs entre 3 vagues de catapultes."),
            lesson: L("Réparation"),
            difficulty: 1, theme: SkyTheme.all[0],
            gaps: 2, cannons: twoCannons,
            buildTime: 34, repairTime: 26, pieceTier: 0, reserve: 6, wind: 0,
            waves: [
                wave(36, .cat(0), .cat(2, at: 4)),
                wave(38, .cat(0), .cat(1, at: 3), .cat(2, at: 8)),
                wave(40, .cat(0), .cat(2), .cat(4, at: 6), .cat(1, at: 12))
            ],
            seed: 202
        ),
        LevelDefinition(
            name: L("Vent d’est"),
            objective: L("Compense le vent pour abattre 3 vagues."),
            lesson: L("Vent"),
            difficulty: 2, theme: SkyTheme.all[5],
            gaps: 2, cannons: twoCannons,
            pieceTier: 1, reserve: 6, wind: 0.55,
            waves: [
                wave(36, .cat(0), .cat(2, at: 5)),
                wave(38, .cat(1), .cat(3, at: 4), .cat(5, at: 8)),
                wave(40, .cat(0), .cat(2, at: 2), .cat(4, at: 6), .cat(6, at: 10))
            ],
            seed: 303
        ),
        LevelDefinition(
            name: L("L’œil de la baliste"),
            objective: L("Protège tes canons des balistes pendant 3 vagues."),
            lesson: L("Balistes"),
            difficulty: 2, theme: SkyTheme.all[2],
            gaps: 2, cannons: threeCannons, outposts: [Cell(11, 5)],
            pieceTier: 1, reserve: 6, wind: 0.3,
            waves: [
                wave(36, .bal(1), .cat(0, at: 5)),
                wave(38, .bal(1), .bal(4, at: 3), .cat(2, at: 6)),
                wave(40, .bal(3), .bal(5, at: 2), .cat(0, at: 4), .cat(4, at: 9))
            ],
            seed: 404
        ),
        LevelDefinition(
            name: L("Les béliers d’airain"),
            objective: L("Empêche les béliers d’atteindre le cristal."),
            lesson: L("Béliers"),
            difficulty: 3, theme: SkyTheme.all[0], island: plateau,
            gaps: 2, cannons: threeCannons, outposts: [Cell(1, 5)],
            pieceTier: 1, reserve: 6, wind: 0.3,
            waves: [
                wave(38, .cat(0), .ram(1, at: 4)),
                wave(40, .cat(2), .ram(0, at: 2), .bal(1, at: 6), .ram(2, at: 10)),
                wave(44, .cat(0), .ram(1, at: 2), .cat(2, at: 3), .ram(0, at: 9), .ram(2, at: 15))
            ],
            seed: 505
        ),
        LevelDefinition(
            name: L("Ombres volantes"),
            objective: L("Abats les dirigeables qui contournent tes murs."),
            lesson: L("Dirigeables"),
            difficulty: 3, theme: SkyTheme.all[3],
            gaps: 2, cannons: threeCannons, outposts: [Cell(6, 9)],
            pieceTier: 2, reserve: 6, wind: 0.35,
            waves: [
                wave(38, .cat(0), .air(0, at: 3)),
                wave(40, .bal(1), .air(1, at: 2), .cat(2, at: 5), .air(0, at: 10)),
                wave(44, .cat(0), .cat(2, at: 2), .air(0, at: 3), .ram(1, at: 7), .air(1, at: 13))
            ],
            seed: 606
        ),
        LevelDefinition(
            name: L("Rafales"),
            objective: L("Tiens 3 vagues malgré des vents violents."),
            lesson: L("Vent fort"),
            difficulty: 3, theme: SkyTheme.all[4], island: crescent,
            gaps: 3, cannons: threeCannons, outposts: [Cell(6, 1)],
            pieceTier: 2, reserve: 6, wind: 1.0,
            waves: [
                wave(38, .cat(0), .bal(1, at: 3), .cat(2, at: 6)),
                wave(42, .cat(3), .ram(1, at: 2), .bal(4, at: 5), .air(0, at: 9)),
                wave(44, .cat(0), .cat(5, at: 2), .bal(1, at: 4), .ram(0, at: 8), .air(1, at: 12))
            ],
            seed: 707
        ),
        LevelDefinition(
            name: L("Cuirasses"),
            objective: L("Perce le blindage des engins cuirassés."),
            lesson: L("Ennemis résistants"),
            difficulty: 4, theme: SkyTheme.all[2],
            gaps: 3, cannons: threeCannons, outposts: [Cell(11, 5), Cell(6, 1)],
            pieceTier: 2, reserve: 6, wind: 0.4,
            waves: [
                wave(40, .cat(0, armored: true), .bal(1, at: 4)),
                wave(44, .cat(0, armored: true), .cat(2, at: 3, armored: true), .ram(1, at: 5, armored: true), .bal(4, at: 8)),
                wave(46, .cat(1, armored: true), .bal(3, at: 2, armored: true), .air(0, at: 4), .ram(2, at: 8, armored: true), .cat(0, at: 12))
            ],
            seed: 808
        ),
        LevelDefinition(
            name: L("Disette de pierre"),
            objective: L("Défends-toi avec très peu de pièces et de temps."),
            lesson: L("Ressources limitées"),
            difficulty: 4, theme: SkyTheme.all[5], island: plateau,
            gaps: 3, cannons: threeCannons, outposts: [Cell(11, 5)],
            buildTime: 20, repairTime: 14, pieceTier: 1, reserve: 3, wind: 0.5,
            waves: [
                wave(38, .cat(0), .cat(2, at: 3), .bal(1, at: 6)),
                wave(40, .cat(1), .ram(1, at: 3), .bal(4, at: 5), .cat(5, at: 9)),
                wave(44, .cat(0, armored: true), .air(0, at: 2), .ram(0, at: 6), .cat(2, at: 9), .bal(3, at: 12))
            ],
            seed: 909
        ),
        LevelDefinition(
            name: L("Le gouffre"),
            objective: L("Bâtis autour des failles et tiens 3 vagues."),
            lesson: L("Terrain accidenté"),
            difficulty: 4, theme: SkyTheme.all[1], island: chasm,
            gaps: 3, cannons: threeCannons, outposts: [Cell(1, 4)],
            pieceTier: 2, reserve: 6, wind: 0.6,
            waves: [
                wave(40, .cat(0), .cat(2, at: 2), .ram(1, at: 5), .bal(1, at: 8)),
                wave(44, .cat(3, armored: true), .air(0, at: 2), .air(1, at: 7), .ram(0, at: 9), .bal(4, at: 11)),
                wave(46, .cat(0, armored: true), .cat(5, at: 2), .bal(1, at: 4), .ram(2, at: 6), .ram(0, at: 12, armored: true), .air(0, at: 15))
            ],
            seed: 1010
        ),
        LevelDefinition(
            name: L("Nuit des mille feux"),
            objective: L("Survis à 4 vagues dans l’obscurité."),
            lesson: L("Assaut prolongé"),
            difficulty: 5, theme: SkyTheme.all[3], island: crescent,
            gaps: 3, cannons: threeCannons, outposts: [Cell(6, 9), Cell(6, 1)],
            pieceTier: 2, reserve: 6, wind: 0.7,
            waves: [
                wave(40, .cat(0), .cat(2, at: 2), .bal(1, at: 4), .ram(1, at: 8)),
                wave(44, .cat(3), .cat(5, at: 2, armored: true), .air(0, at: 4), .bal(4, at: 6), .ram(0, at: 10)),
                wave(46, .cat(0, armored: true), .bal(1, at: 2), .bal(6, at: 4), .ram(2, at: 6), .air(1, at: 9), .air(0, at: 14)),
                wave(48, .cat(0, armored: true), .cat(2, at: 2), .cat(4, at: 5), .ram(1, at: 6), .ram(0, at: 11, armored: true), .air(0, at: 8))
            ],
            seed: 1111
        ),
        LevelDefinition(
            name: L("Le siège du Zénith"),
            objective: L("Défends la grande citadelle contre l’assaut final."),
            lesson: L("Bataille finale"),
            difficulty: 5, theme: SkyTheme.all[0], island: citadel,
            ringHalfWidth: 4, ringHalfHeight: 3, gaps: 4,
            cannons: [Cell(9, 7), Cell(9, 3), Cell(3, 5), Cell(9, 5)],
            buildTime: 34, repairTime: 24, pieceTier: 2, reserve: 7, wind: 0.8,
            waves: [
                wave(42, .cat(0), .cat(2, at: 2), .bal(1, at: 4), .ram(1, at: 6), .air(0, at: 10)),
                wave(46, .cat(3, armored: true), .cat(5, at: 2), .bal(4, at: 3), .ram(0, at: 6), .ram(2, at: 10), .air(1, at: 12)),
                wave(48, .cat(0, armored: true), .cat(2, at: 2), .bal(6, at: 4), .bal(7, at: 6), .air(0, at: 5), .air(1, at: 11), .ram(1, at: 9, armored: true)),
                wave(52, .cat(0, armored: true), .cat(3, at: 2), .cat(5, at: 4, armored: true), .bal(1, at: 3), .ram(0, at: 5, armored: true), .ram(2, at: 9), .air(0, at: 7, armored: true), .air(1, at: 13))
            ],
            seed: 1212
        )
    ]

    static let survival = LevelDefinition(
        name: L("Survie"),
        objective: L("Tiens le plus de vagues possible."),
        lesson: L("Vagues sans fin"),
        difficulty: 4, theme: SkyTheme.all[3],
        gaps: 2, cannons: threeCannons, outposts: [Cell(11, 5), Cell(6, 9)],
        pieceTier: 2, reserve: 6, wind: 0.5,
        endless: true, seed: 0x5EED
    )

    /// Carte commune aux deux joueurs. Duel : vagues sans fin, de plus en plus dures, jusqu'à la
    /// chute d'un cristal. Alliance : cinq vagues à repousser chacun de son côté.
    static func multiplayer(seed: UInt64, endless: Bool) -> LevelDefinition {
        var rng = SeededRNG(seed: seed)
        let theme = SkyTheme.all[rng.int(SkyTheme.all.count)]
        let waves = endless ? [] : (0..<5).map { WaveGenerator.make(index: $0 + 1, seed: seed) }
        return LevelDefinition(
            name: endless ? L("Duel") : L("Alliance"),
            objective: endless ? L("Tiens plus longtemps que ton adversaire.") : L("Repoussez 5 vagues, chacun sa citadelle."),
            lesson: L("Deux joueurs"),
            difficulty: 3, theme: theme,
            gaps: 2, cannons: threeCannons, outposts: [Cell(11, 5), Cell(6, 9)],
            buildTime: 26, repairTime: 18, pieceTier: 2, reserve: 6, wind: rng.range(0.2...0.6),
            waves: waves, endless: endless, seed: seed
        )
    }

    static func todayKey(_ date: Date = Date()) -> String {
        let formatter = DateFormatter()
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter.string(from: date)
    }

    /// Défi du jour : entièrement dérivé de la date de l'appareil, sans serveur.
    static func daily(key: String) -> LevelDefinition {
        var hash: UInt64 = 0xCBF2_9CE4_8422_2325
        for byte in key.utf8 {
            hash = (hash ^ UInt64(byte)) &* 0x0000_0100_0000_01B3
        }
        var rng = SeededRNG(seed: hash)
        let theme = SkyTheme.all[rng.int(SkyTheme.all.count)]
        let island = islands[rng.int(islands.count)]
        let wind = rng.range(0.3...1.0)
        let gaps = 2 + rng.int(2)
        let reserve = 5 + rng.int(3)
        let offset = 2 + rng.int(3)
        let waves = (0..<4).map { WaveGenerator.make(index: $0 + offset, seed: hash) }
        return LevelDefinition(
            name: L("Défi du %@", key.suffix(5).replacingOccurrences(of: "-", with: "/")),
            objective: L("Repousse les 4 vagues du jour avec le meilleur score."),
            lesson: L("Défi quotidien"),
            difficulty: 4, theme: theme, island: island,
            gaps: gaps, cannons: threeCannons, outposts: [Cell(11, 5), Cell(6, 9)],
            pieceTier: 2, reserve: reserve, wind: wind,
            waves: waves, seed: hash
        )
    }
}
