import SpriteKit

/// Ciel en plusieurs plans : dégradé, étoiles, îles lointaines et nuages en dérive lente.
final class Backdrop: SKNode {
    private let theme: SkyTheme
    private let reduce: Bool

    init(theme: SkyTheme, reduce: Bool = false) {
        self.theme = theme
        self.reduce = reduce
        super.init()
        zPosition = -100
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) n'est pas utilisé")
    }

    func rebuild(size: CGSize) {
        removeAllChildren()
        guard size.width > 0, size.height > 0 else { return }
        var rng = SeededRNG(seed: 4242)

        let sky = SKSpriteNode(texture: Art.sky(theme), size: size)
        sky.position = CGPoint(x: size.width / 2, y: size.height / 2)
        sky.zPosition = 0
        addChild(sky)

        // Décor peint, s'il est embarqué : il remplit l'écran sans se déformer et remplace
        // les astres et les îles lointaines dessinés par le code.
        if let painting = Backdrop.painting(for: theme) {
            let image = SKSpriteNode(texture: painting)
            let fit = max(size.width / painting.size().width, size.height / painting.size().height)
            image.setScale(fit)
            image.position = sky.position
            image.zPosition = 0.5
            addChild(image)
            // Un voile de la couleur du ciel calme le centre, là où se joue la partie.
            let veil = SKSpriteNode(texture: Art.glow, size: CGSize(width: size.width * 1.5, height: size.height * 1.5))
            veil.position = sky.position
            veil.color = UIColor(hex: theme.mid).blended(with: UIColor(hex: theme.top), 0.5)
            veil.colorBlendFactor = 1
            veil.alpha = 0.35
            veil.zPosition = 0.6
            addChild(veil)
            addClouds(size: size, rng: &rng, count: 3, alpha: 0.12...0.28)
            addWeather(size: size, rng: &rng)
            return
        }

        if theme.stars {
            for _ in 0..<46 {
                let star = SKSpriteNode(texture: Art.glow, size: CGSize(width: 5, height: 5))
                star.position = CGPoint(x: rng.range(0...1) * size.width, y: (0.35 + rng.range(0...0.65)) * size.height)
                star.alpha = rng.range(0.3...0.9)
                star.zPosition = 1
                star.blendMode = .add
                let twinkle = SKAction.sequence([
                    .fadeAlpha(to: 0.2, duration: rng.range(1.2...2.6)),
                    .fadeAlpha(to: 0.9, duration: rng.range(1.2...2.6))
                ])
                star.run(.repeatForever(twinkle))
                addChild(star)
            }
        }

        addOrb(size: size)

        let islands: [(CGFloat, CGFloat, CGFloat, CGFloat)] = [(0.12, 0.8, 0.55, 0.3), (0.5, 0.88, 0.4, 0.22), (0.86, 0.72, 0.7, 0.36), (0.68, 0.16, 0.5, 0.26)]
        for spec in islands {
            let island = SKSpriteNode(texture: Art.farIsland)
            island.setScale(spec.2 * max(min(size.width, size.height) / 420, 0.8))
            island.position = CGPoint(x: spec.0 * size.width, y: spec.1 * size.height)
            island.color = UIColor(hex: theme.top)
            island.colorBlendFactor = 1
            island.alpha = spec.3
            island.zPosition = 2
            let bob = SKAction.sequence([
                .moveBy(x: 0, y: 6, duration: rng.range(3...5)),
                .moveBy(x: 0, y: -6, duration: rng.range(3...5))
            ])
            bob.timingMode = .easeInEaseOut
            island.run(.repeatForever(bob))
            addChild(island)
        }

        addClouds(size: size, rng: &rng, count: 6, alpha: 0.25...0.55)
        addWeather(size: size, rng: &rng)
    }

    private static var paintings: [String: SKTexture] = [:]

    /// Décor peint de la palette, chargé une seule fois.
    private static func painting(for theme: SkyTheme) -> SKTexture? {
        if let cached = paintings[theme.name] { return cached }
        guard let index = SkyTheme.all.firstIndex(where: { $0.name == theme.name }),
              let image = UIImage(named: "decor-\(index).jpg") else { return nil }
        let texture = SKTexture(image: image)
        paintings[theme.name] = texture
        return texture
    }

    private func addClouds(size: CGSize, rng: inout SeededRNG, count: Int, alpha: ClosedRange<Double>) {
        let span = size.width + 440
        for i in 0..<count {
            let cloud = SKSpriteNode(texture: Art.cloud)
            let scale = rng.range(0.6...1.5) * max(min(size.width, size.height) / 420, 0.8)
            cloud.setScale(scale)
            cloud.color = UIColor(hex: theme.cloud)
            cloud.colorBlendFactor = 1
            cloud.alpha = rng.range(alpha)
            cloud.zPosition = 3
            let startX = -220 + rng.range(0...1) * span
            cloud.position = CGPoint(x: startX, y: (0.1 + 0.85 * Double(i) / Double(max(count - 1, 1))) * size.height)
            let speed = rng.range(6...14)
            let endX = size.width + 220
            let firstLeg = SKAction.moveTo(x: endX, duration: Double(endX - startX) / speed)
            let loop = SKAction.sequence([
                .moveTo(x: -220, duration: 0),
                .moveTo(x: endX, duration: Double(span) / speed)
            ])
            cloud.run(.sequence([firstLeg, .repeatForever(loop)]))
            addChild(cloud)
        }
    }

    /// Soleil, lune ou éclipse, selon le décor.
    private func addOrb(size: CGSize) {
        guard theme.orb != .none else { return }
        let unit = min(size.width, size.height)
        let spot: CGPoint
        let tint: UIColor
        switch theme.orb {
        case .sun:
            spot = CGPoint(x: size.width * 0.8, y: size.height * 0.78)
            tint = UIColor(hex: theme.bottom).blended(with: .white, 0.5)
        case .moon:
            spot = CGPoint(x: size.width * 0.2, y: size.height * 0.82)
            tint = UIColor(hex: 0xE8EEFF)
        default:
            spot = CGPoint(x: size.width * 0.72, y: size.height * 0.8)
            tint = UIColor(hex: 0xFF8A65)
        }
        let halo = SKSpriteNode(texture: Art.glow, size: CGSize(width: unit * 0.9, height: unit * 0.9))
        halo.position = spot
        halo.color = tint
        halo.colorBlendFactor = 1
        halo.blendMode = .add
        halo.alpha = theme.orb == .moon ? 0.3 : 0.5
        halo.zPosition = 1
        let pulse = SKAction.sequence([.scale(to: 1.08, duration: 4), .scale(to: 0.95, duration: 4)])
        pulse.timingMode = .easeInEaseOut
        halo.run(.repeatForever(pulse))
        addChild(halo)

        let disc = SKSpriteNode(texture: Art.disc, size: CGSize(width: unit * 0.16, height: unit * 0.16))
        disc.position = spot
        disc.color = theme.orb == .eclipse ? UIColor(hex: 0x07030F) : tint
        disc.colorBlendFactor = 1
        disc.zPosition = 1.5
        addChild(disc)
        if theme.orb == .eclipse {
            let corona = SKSpriteNode(texture: Art.ring, size: CGSize(width: unit * 0.19, height: unit * 0.19))
            corona.position = spot
            corona.color = tint
            corona.colorBlendFactor = 1
            corona.blendMode = .add
            corona.zPosition = 1.6
            addChild(corona)
        } else if theme.orb == .moon {
            // Un croissant : un second disque, couleur du ciel, masque une partie de la lune.
            let bite = SKSpriteNode(texture: Art.disc, size: CGSize(width: unit * 0.14, height: unit * 0.14))
            bite.position = spot + CGPoint(x: unit * 0.04, y: unit * 0.02)
            bite.color = UIColor(hex: theme.top).blended(with: UIColor(hex: theme.mid), 0.25)
            bite.colorBlendFactor = 1
            bite.zPosition = 1.7
            addChild(bite)
        }
    }

    /// Pluie, neige, braises, pétales, lucioles ou cendres : derrière le plateau, pour ne
    /// jamais gêner la lecture du jeu.
    private func addWeather(size: CGSize, rng: inout SeededRNG) {
        struct Flake {
            var texture: SKTexture
            var size: CGSize
            var color: UIColor
            var count: Int
            var fall: ClosedRange<Double>
            var drift: ClosedRange<Double>
            var alpha: ClosedRange<Double>
            var glow = false
            var spin = false
        }
        let flake: Flake
        switch theme.weather {
        case .clear:
            return
        case .rain:
            flake = Flake(texture: Art.streak, size: CGSize(width: 2, height: 18), color: UIColor(hex: 0xCFE2FF),
                          count: 54, fall: 520...760, drift: -90 ... -60, alpha: 0.25...0.5)
        case .snow:
            flake = Flake(texture: Art.glow, size: CGSize(width: 9, height: 9), color: .white,
                          count: 44, fall: 34...70, drift: -26...26, alpha: 0.5...0.95)
        case .ash:
            flake = Flake(texture: Art.glow, size: CGSize(width: 7, height: 7), color: UIColor(hex: theme.cloud),
                          count: 36, fall: 18...44, drift: 30...80, alpha: 0.35...0.7)
        case .embers:
            flake = Flake(texture: Art.glow, size: CGSize(width: 8, height: 8), color: UIColor(hex: 0xFF9A3D),
                          count: 30, fall: -70 ... -30, drift: -20...30, alpha: 0.5...1, glow: true)
        case .petals:
            flake = Flake(texture: Art.petal, size: CGSize(width: 9, height: 6), color: UIColor(hex: 0xFFC2D6),
                          count: 28, fall: 30...60, drift: 20...70, alpha: 0.6...0.95, spin: true)
        case .fireflies:
            flake = Flake(texture: Art.glow, size: CGSize(width: 10, height: 10), color: UIColor(hex: 0xE9FF8A),
                          count: 22, fall: -10...10, drift: -14...14, alpha: 0.4...1, glow: true)
        }
        let count = reduce ? flake.count / 3 : flake.count
        for _ in 0..<count {
            let node = SKSpriteNode(texture: flake.texture, size: flake.size)
            node.color = flake.color
            node.colorBlendFactor = 1
            node.alpha = rng.range(flake.alpha)
            node.zPosition = 4
            if flake.glow { node.blendMode = .add }
            let start = CGPoint(x: rng.range(0...1) * size.width, y: rng.range(0...1) * size.height)
            node.position = start
            let vy = rng.range(flake.fall), vx = rng.range(flake.drift)
            if theme.weather == .rain { node.zRotation = CGFloat(atan2(vx, vy)) }

            if theme.weather == .fireflies {
                // Les lucioles errent autour de leur point de départ en clignotant.
                let wander = SKAction.sequence([
                    .moveBy(x: vx * 3, y: vy * 3 + 12, duration: rng.range(2.5...4.5)),
                    .moveBy(x: -vx * 3, y: -vy * 3 - 12, duration: rng.range(2.5...4.5))
                ])
                wander.timingMode = .easeInEaseOut
                node.run(.repeatForever(wander))
                node.run(.repeatForever(.sequence([.fadeAlpha(to: 0.1, duration: rng.range(0.8...1.8)),
                                                   .fadeAlpha(to: 1, duration: rng.range(0.8...1.8))])))
            } else {
                // Chaque flocon traverse l'écran puis repart du bord opposé.
                let speed = max(abs(vy), 8)
                let downward = vy > 0
                let exitY: CGFloat = downward ? -20 : size.height + 20
                let enterY: CGFloat = downward ? size.height + 20 : -20
                let first = Double(abs(start.y - exitY)) / speed
                let full = Double(size.height + 40) / speed
                let firstLeg = SKAction.move(to: CGPoint(x: start.x + CGFloat(vx * first), y: exitY), duration: first)
                let loop = SKAction.sequence([
                    .move(to: CGPoint(x: start.x - CGFloat(vx * full) / 2, y: enterY), duration: 0),
                    .move(to: CGPoint(x: start.x + CGFloat(vx * full) / 2, y: exitY), duration: full)
                ])
                node.run(.sequence([firstLeg, .repeatForever(loop)]))
                if flake.spin { node.run(.repeatForever(.rotate(byAngle: .pi * 2, duration: rng.range(1.5...3.5)))) }
            }
            addChild(node)
        }
    }
}
