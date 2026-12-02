import SwiftUI

/// Les Bricolos de l'écran de fin : ils dansent après une victoire, ils pleurent à chaudes
/// larmes après une défaite. Pure décoration, ignorée par VoiceOver.
struct CreatureDance: View {
    let victory: Bool
    @Environment(\.isNarrow) private var narrow
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let count = narrow ? 3 : 5
        TimelineView(.animation(paused: reduceMotion)) { context in
            let t = context.date.timeIntervalSinceReferenceDate
            HStack(spacing: 6) {
                ForEach(0..<count, id: \.self) { i in
                    let phase = t * 2 * .pi * 1.6 - Double(i) * 0.7
                    let jump = victory && !reduceMotion ? max(0, sin(phase)) : 0
                    let pose: CreaturePose = victory ? (jump > 0.4 || reduceMotion ? .cheer : .stand) : .cry
                    let flip: CGFloat = victory && !reduceMotion && sin(phase / 2) < 0 ? -1 : 1
                    let sob: CGFloat = victory || reduceMotion ? 0 : CGFloat(sin(t * 40 + Double(i) * 1.7)) * 0.8
                    Image(uiImage: Art.creatureImage(.bricolo, pose))
                        .resizable()
                        .interpolation(.high)
                        .frame(width: 30, height: 37)
                        .scaleEffect(x: flip, y: 1)
                        .offset(x: sob, y: -CGFloat(jump) * 10)
                }
            }
        }
        .frame(height: 48)
        .accessibilityHidden(true)
    }
}
