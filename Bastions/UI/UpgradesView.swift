import SwiftUI

extension UpgradeKind {
    var tint: Color {
        switch self {
        case .reinforcedWall: return Palette.mist
        case .powerCannon: return Palette.coral
        case .fastRepair: return Palette.gold
        case .shield: return Palette.turquoise
        case .scatterShot: return Palette.violet
        case .extraPieces: return Color(hex: 0xFFB36B)
        }
    }
}

struct UpgradesView: View {
    @Environment(\.isNarrow) private var narrow
    @EnvironmentObject private var router: AppRouter
    @EnvironmentObject private var store: ProgressStore

    var body: some View {
        ZStack {
            SkyBackground()
            VStack(spacing: 10) {
                ScreenHeader(title: L("Améliorations"), trailing: L("%lld éclats", store.data.shards)) { router.go(.menu) }
                ScrollView {
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 12), count: narrow ? 2 : 3), spacing: 12) {
                        ForEach(UpgradeKind.allCases) { kind in
                            UpgradeCard(kind: kind)
                        }
                    }
                    Text("Les éclats se gagnent à la fin de chaque partie. Ces améliorations sont permanentes.")
                        .font(.rounded(13, .medium))
                        .foregroundStyle(.white.opacity(0.7))
                        .padding(.top, 6)
                }
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 12)
        }
    }
}

private struct UpgradeCard: View {
    let kind: UpgradeKind
    @EnvironmentObject private var store: ProgressStore

    var body: some View {
        let level = store.level(of: kind)
        let maxed = level >= UpgradeKind.maxPermanent
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Image(systemName: kind.icon)
                    .font(.system(size: 22, weight: .bold))
                    .foregroundStyle(kind.tint)
                Text(kind.title)
                    .font(.rounded(17)).foregroundStyle(.white)
                    .lineLimit(2).minimumScaleFactor(0.8)
            }
            Text(kind.summary)
                .font(.rounded(13, .medium))
                .foregroundStyle(.white.opacity(0.8))
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
            HStack(spacing: 5) {
                ForEach(0..<UpgradeKind.maxPermanent, id: \.self) { i in
                    Capsule()
                        .fill(i < level ? kind.tint : Color.white.opacity(0.18))
                        .frame(height: 7)
                }
            }
            Button {
                store.buy(kind)
                AudioManager.shared.play(.upgrade)
                Haptics.success()
            } label: {
                if maxed {
                    Text("Maximum")
                } else {
                    Label("\(UpgradeKind.cost(forLevel: level))", systemImage: "diamond.fill")
                }
            }
            .buttonStyle(BastionButtonStyle(kind: .primary, height: 44))
            .disabled(!store.canBuy(kind))
        }
        .padding(14)
        .frame(minHeight: 190, alignment: .topLeading)
        .panel()
    }
}
