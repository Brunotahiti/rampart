import SwiftUI

extension Color {
    init(hex: UInt32, alpha: Double = 1) {
        self.init(.sRGB,
                  red: Double((hex >> 16) & 0xFF) / 255,
                  green: Double((hex >> 8) & 0xFF) / 255,
                  blue: Double(hex & 0xFF) / 255,
                  opacity: alpha)
    }
}

/// Vrai quand la fenêtre est étroite en paysage (iPhone Duo replié, petits iPhone) :
/// les écrans resserrent alors leurs colonnes et leurs textes.
private struct NarrowLayoutKey: EnvironmentKey {
    static let defaultValue = false
}

extension EnvironmentValues {
    var isNarrow: Bool {
        get { self[NarrowLayoutKey.self] }
        set { self[NarrowLayoutKey.self] = newValue }
    }
}

private struct PortraitLayoutKey: EnvironmentKey {
    static let defaultValue = false
}

extension EnvironmentValues {
    /// Vrai sur les grands écrans tenus en portrait (iPhone Duo déplié, iPad).
    var isPortrait: Bool {
        get { self[PortraitLayoutKey.self] }
        set { self[PortraitLayoutKey.self] = newValue }
    }
}

/// Côte à côte en paysage, l'un sous l'autre en portrait.
struct AdaptiveStack<Content: View>: View {
    @Environment(\.isPortrait) private var portrait
    var alignment: VerticalAlignment = .center
    var spacing: CGFloat = 12
    @ViewBuilder var content: () -> Content

    var body: some View {
        let layout = portrait ? AnyLayout(VStackLayout(spacing: spacing))
                              : AnyLayout(HStackLayout(alignment: alignment, spacing: spacing))
        layout { content() }
    }
}

enum Palette {
    static let night = Color(hex: 0x0B1030)
    static let deep = Color(hex: 0x1A2260)
    static let turquoise = Color(hex: 0x2ED3C6)
    static let gold = Color(hex: 0xF5B94A)
    static let coral = Color(hex: 0xFF6B5E)
    static let violet = Color(hex: 0x8B5CF6)
    static let mist = Color(hex: 0xDCE4F5)
}

extension Font {
    static func rounded(_ size: CGFloat, _ weight: Font.Weight = .bold) -> Font {
        .system(size: size, weight: weight, design: .rounded)
    }
}

/// Bouton du jeu avec états normal, pressé et désactivé.
struct BastionButtonStyle: ButtonStyle {
    enum Kind { case primary, secondary, danger, quiet }

    var kind: Kind = .secondary
    var height: CGFloat = 48

    func makeBody(configuration: Configuration) -> some View {
        Face(configuration: configuration, kind: kind, height: height)
    }

    private struct Face: View {
        let configuration: ButtonStyleConfiguration
        let kind: Kind
        let height: CGFloat
        @Environment(\.isEnabled) private var isEnabled

        private var colors: [Color] {
            switch kind {
            case .primary: return [Color(hex: 0xFFD98A), Palette.gold]
            case .secondary: return [Color(hex: 0x33408F), Color(hex: 0x1B2360)]
            case .danger: return [Color(hex: 0xFF8D7E), Color(hex: 0xE04A3F)]
            case .quiet: return [Color.white.opacity(0.1), Color.white.opacity(0.05)]
            }
        }

        var body: some View {
            let shape = RoundedRectangle(cornerRadius: 14, style: .continuous)
            configuration.label
                .font(.rounded(17))
                .foregroundStyle(kind == .primary ? Palette.night : Color.white)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .padding(.horizontal, 12)
                .frame(maxWidth: .infinity, minHeight: height)
                .background(shape.fill(LinearGradient(colors: colors, startPoint: .top, endPoint: .bottom)))
                .overlay(shape.strokeBorder(Color.white.opacity(0.25), lineWidth: 1))
                .shadow(color: .black.opacity(0.35), radius: configuration.isPressed ? 1 : 5, y: configuration.isPressed ? 1 : 3)
                .scaleEffect(configuration.isPressed ? 0.95 : 1)
                .brightness(configuration.isPressed ? -0.1 : 0)
                .saturation(isEnabled ? 1 : 0.15)
                .opacity(isEnabled ? 1 : 0.45)
                .contentShape(shape)
                .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
        }
    }
}

struct PanelModifier: ViewModifier {
    var radius: CGFloat = 18

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        content
            .background(shape.fill(Palette.night.opacity(0.78)))
            .overlay(shape.strokeBorder(Color.white.opacity(0.14), lineWidth: 1))
    }
}

extension View {
    func panel(radius: CGFloat = 18) -> some View {
        modifier(PanelModifier(radius: radius))
    }
}

/// Silhouette d'île flottante, partagée par le fond des menus et la carte de campagne.
struct FloatingIslandShape: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        let w = rect.width, h = rect.height
        path.addEllipse(in: CGRect(x: rect.minX, y: rect.minY, width: w, height: h * 0.42))
        let y = rect.minY + h * 0.21
        path.move(to: CGPoint(x: rect.minX + w * 0.03, y: y))
        path.addLine(to: CGPoint(x: rect.minX + w * 0.97, y: y))
        path.addLine(to: CGPoint(x: rect.minX + w * 0.74, y: rect.minY + h * 0.6))
        path.addLine(to: CGPoint(x: rect.minX + w * 0.62, y: rect.minY + h * 0.52))
        path.addLine(to: CGPoint(x: rect.minX + w * 0.5, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.minX + w * 0.38, y: rect.minY + h * 0.62))
        path.addLine(to: CGPoint(x: rect.minX + w * 0.24, y: rect.minY + h * 0.7))
        path.closeSubpath()
        return path
    }
}

/// Fond animé des menus : dégradé, étoiles, îles lointaines et nuages.
struct SkyBackground: View {
    var body: some View {
        ZStack {
            LinearGradient(
                colors: [Color(hex: 0x070B26), Color(hex: 0x1F2470), Color(hex: 0x7B3FA0), Color(hex: 0xFF8A65)],
                startPoint: .top, endPoint: .bottom
            )
            TimelineView(.animation(minimumInterval: 1.0 / 30.0)) { timeline in
                Canvas { context, size in
                    let t = timeline.date.timeIntervalSinceReferenceDate
                    var rng = SeededRNG(seed: 9)
                    for _ in 0..<50 {
                        let x = rng.unit() * size.width
                        let y = rng.unit() * size.height * 0.6
                        let twinkle = 0.35 + 0.35 * sin(t * rng.range(0.6...1.6) + rng.range(0...6))
                        context.fill(Path(ellipseIn: CGRect(x: x, y: y, width: 2.2, height: 2.2)),
                                     with: .color(.white.opacity(twinkle)))
                    }
                    let islands: [(Double, Double, Double, Double)] = [(0.08, 0.5, 150, 0.35), (0.78, 0.32, 210, 0.3), (0.5, 0.7, 120, 0.22)]
                    for (i, spec) in islands.enumerated() {
                        let bob = sin(t * 0.5 + Double(i) * 2) * 6
                        let rect = CGRect(x: spec.0 * size.width, y: spec.1 * size.height + bob, width: spec.2, height: spec.2 * 0.7)
                        context.fill(FloatingIslandShape().path(in: rect), with: .color(Color(hex: 0x0B1030, alpha: spec.3)))
                    }
                    var soft = context
                    soft.addFilter(.blur(radius: 14))
                    for i in 0..<6 {
                        let speed = rng.range(5...12)
                        let width = rng.range(180...340)
                        let span = Double(size.width) + width * 2
                        let x = (rng.unit() * span + t * speed).truncatingRemainder(dividingBy: span) - width
                        let y = (0.15 + 0.14 * Double(i)) * size.height
                        soft.fill(Path(ellipseIn: CGRect(x: x, y: y, width: width, height: width * 0.22)),
                                  with: .color(Color(hex: 0xFFC2B0, alpha: 0.16)))
                    }
                }
            }
        }
        .ignoresSafeArea()
    }
}

/// Emblème original du jeu : un cristal gardé par deux tours crénelées.
struct LogoMark: View {
    var body: some View {
        Canvas { context, size in
            let w = size.width, h = size.height
            let stone = GraphicsContext.Shading.linearGradient(
                Gradient(colors: [Palette.mist, Color(hex: 0x6F7B96)]),
                startPoint: CGPoint(x: 0, y: h * 0.4), endPoint: CGPoint(x: 0, y: h))
            let outline = Color(hex: 0x1B2145)

            context.fill(Path(ellipseIn: CGRect(x: w * 0.2, y: 0, width: w * 0.6, height: h * 0.75)),
                         with: .radialGradient(Gradient(colors: [Palette.turquoise.opacity(0.55), .clear]),
                                               center: CGPoint(x: w * 0.5, y: h * 0.36), startRadius: 0, endRadius: w * 0.36))

            func tower(_ x: CGFloat) -> Path {
                var path = Path()
                let tw = w * 0.2, top = h * 0.42, merlon = tw / 5
                path.addRoundedRect(in: CGRect(x: x, y: top + merlon, width: tw, height: h - top - merlon), cornerSize: CGSize(width: 4, height: 4))
                for i in [0, 2, 4] {
                    path.addRect(CGRect(x: x + CGFloat(i) * merlon, y: top, width: merlon, height: merlon + 2))
                }
                return path
            }
            var wall = Path()
            wall.addRect(CGRect(x: w * 0.22, y: h * 0.68, width: w * 0.56, height: h * 0.32))
            context.fill(wall, with: stone)
            context.stroke(wall, with: .color(outline), lineWidth: 2)
            var gate = Path()
            gate.addRoundedRect(in: CGRect(x: w * 0.44, y: h * 0.78, width: w * 0.12, height: h * 0.3), cornerSize: CGSize(width: w * 0.06, height: w * 0.06))
            context.fill(gate, with: .color(outline))
            for x in [w * 0.06, w * 0.74] {
                context.fill(tower(x), with: stone)
                context.stroke(tower(x), with: .color(outline), lineWidth: 2)
            }
            context.stroke(Path { $0.move(to: CGPoint(x: w * 0.22, y: h * 0.68)); $0.addLine(to: CGPoint(x: w * 0.78, y: h * 0.68)) },
                           with: .color(Palette.gold), lineWidth: 3)

            var crystal = Path()
            crystal.move(to: CGPoint(x: w * 0.5, y: h * 0.04))
            crystal.addLine(to: CGPoint(x: w * 0.63, y: h * 0.3))
            crystal.addLine(to: CGPoint(x: w * 0.5, y: h * 0.64))
            crystal.addLine(to: CGPoint(x: w * 0.37, y: h * 0.3))
            crystal.closeSubpath()
            context.fill(crystal, with: .linearGradient(
                Gradient(colors: [Color(hex: 0xB6FFF6), Palette.turquoise, Palette.violet]),
                startPoint: CGPoint(x: w * 0.4, y: 0), endPoint: CGPoint(x: w * 0.6, y: h * 0.64)))
            var facet = Path()
            facet.move(to: CGPoint(x: w * 0.5, y: h * 0.04))
            facet.addLine(to: CGPoint(x: w * 0.5, y: h * 0.3))
            facet.addLine(to: CGPoint(x: w * 0.37, y: h * 0.3))
            facet.closeSubpath()
            context.fill(facet, with: .color(.white.opacity(0.4)))
            context.stroke(crystal, with: .color(.white.opacity(0.9)), lineWidth: 2)
        }
        .aspectRatio(1.25, contentMode: .fit)
    }
}

struct LogoView: View {
    var scale: CGFloat = 1

    var body: some View {
        VStack(spacing: 4 * scale) {
            LogoMark()
                .frame(height: 110 * scale)
            Text("BASTIONS")
                .font(.system(size: 46 * scale, weight: .black, design: .rounded))
                .tracking(6 * scale)
                .lineLimit(1)
                .minimumScaleFactor(0.5)
                .foregroundStyle(LinearGradient(colors: [Color(hex: 0xFFE9B0), Palette.gold], startPoint: .top, endPoint: .bottom))
                .shadow(color: .black.opacity(0.5), radius: 6, y: 4)
            Text("L’ÈRE DES SIÈGES")
                .font(.rounded(15 * scale))
                .tracking(5 * scale)
                .lineLimit(1)
                .minimumScaleFactor(0.5)
                .foregroundStyle(Palette.turquoise)
        }
    }
}

struct ScreenHeader: View {
    let title: String
    var trailing: String?
    var trailingIcon = "diamond.fill"
    var trailingTint = Palette.turquoise
    let onBack: () -> Void

    var body: some View {
        HStack(spacing: 14) {
            Button(action: onBack) {
                Label("Menu", systemImage: "chevron.left")
            }
            .buttonStyle(BastionButtonStyle(kind: .quiet, height: 44))
            .frame(width: 110)
            Text(title)
                .font(.rounded(26, .heavy))
                .foregroundStyle(.white)
            Spacer()
            if let trailing {
                ShardChip(text: trailing, icon: trailingIcon, tint: trailingTint)
            }
        }
    }
}

struct ShardChip: View {
    let text: String
    var icon = "diamond.fill"
    var tint = Palette.turquoise

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: icon).font(.system(size: 15, weight: .bold)).foregroundStyle(tint)
            Text(text).font(.rounded(17)).foregroundStyle(.white).lineLimit(1).fixedSize()
        }
        .padding(.horizontal, 14)
        .frame(height: 40)
        .panel(radius: 20)
    }
}

struct PieceView: View {
    let piece: Piece
    var cell: CGFloat = 13
    var color: Color = Palette.mist

    var body: some View {
        let cells = piece.cells
        let rows = piece.height
        ZStack(alignment: .topLeading) {
            ForEach(cells, id: \.self) { item in
                RoundedRectangle(cornerRadius: 3, style: .continuous)
                    .fill(color)
                    .frame(width: cell - 2, height: cell - 2)
                    .offset(x: CGFloat(item.c) * cell + 1, y: CGFloat(rows - 1 - item.r) * cell + 1)
            }
        }
        .frame(width: CGFloat(piece.width) * cell, height: CGFloat(rows) * cell, alignment: .topLeading)
    }
}
