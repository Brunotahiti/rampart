import SpriteKit

/// Ciel en plusieurs plans : dégradé, étoiles, îles lointaines et nuages en dérive lente.
final class Backdrop: SKNode {
    private let theme: SkyTheme

    init(theme: SkyTheme) {
        self.theme = theme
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

        let span = size.width + 440
        for i in 0..<6 {
            let cloud = SKSpriteNode(texture: Art.cloud)
            let scale = rng.range(0.6...1.5) * max(min(size.width, size.height) / 420, 0.8)
            cloud.setScale(scale)
            cloud.color = UIColor(hex: theme.cloud)
            cloud.colorBlendFactor = 1
            cloud.alpha = rng.range(0.25...0.55)
            cloud.zPosition = 3
            let startX = -220 + rng.range(0...1) * span
            cloud.position = CGPoint(x: startX, y: (0.1 + 0.85 * Double(i) / 5) * size.height)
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
}
