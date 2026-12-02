import SwiftUI

struct CampaignMapView: View {
    @EnvironmentObject private var router: AppRouter
    @EnvironmentObject private var store: ProgressStore
    @State private var selected = 0
    @Environment(\.isNarrow) private var narrow
    @Environment(\.isPortrait) private var portrait
    @ObservedObject private var hinge = HingeMonitor.shared

    private let spacing: CGFloat = 150
    private let sidePadding: CGFloat = 24

    private func rise(_ index: Int, height: CGFloat) -> CGFloat {
        CGFloat(sin(Double(index) * 1.15)) * height * 0.2
    }

    var body: some View {
        ZStack {
            SkyBackground()
            GeometryReader { screen in
            // Appareil déplié : la fiche du niveau occupe l'écran du bas, la carte celui du haut.
            let lower = (screen.size.height + screen.safeAreaInsets.top + screen.safeAreaInsets.bottom) / 2 - screen.safeAreaInsets.bottom
            VStack(spacing: 10) {
                ScreenHeader(title: L("Campagne"), trailing: L("%lld étoiles", store.totalStars),
                             trailingIcon: "star.fill", trailingTint: Palette.gold) { router.go(.menu) }
                AdaptiveStack(spacing: 14) {
                    GeometryReader { geo in
                        ScrollViewReader { proxy in
                            ScrollView(.horizontal, showsIndicators: false) {
                                HStack(spacing: 0) {
                                    ForEach(LevelCatalog.campaign.indices, id: \.self) { index in
                                        LevelNode(index: index,
                                                  stars: store.data.stars[index] ?? 0,
                                                  locked: index >= store.data.unlocked,
                                                  selected: index == selected) {
                                            AudioManager.shared.play(.tap)
                                            withAnimation(.easeOut(duration: 0.2)) { selected = index }
                                        }
                                        .offset(y: rise(index, height: geo.size.height))
                                        .frame(width: spacing, height: geo.size.height)
                                        .id(index)
                                    }
                                }
                                .padding(.horizontal, sidePadding)
                                .background(alignment: .topLeading) {
                                    Path { path in
                                        for index in LevelCatalog.campaign.indices {
                                            let p = CGPoint(x: sidePadding + spacing * (CGFloat(index) + 0.5),
                                                            y: geo.size.height / 2 + rise(index, height: geo.size.height) - 14)
                                            if index == 0 { path.move(to: p) } else { path.addLine(to: p) }
                                        }
                                    }
                                    .stroke(Color.white.opacity(0.45), style: StrokeStyle(lineWidth: 3, lineCap: .round, dash: [2, 10]))
                                }
                            }
                            .onAppear {
                                DispatchQueue.main.async { proxy.scrollTo(store.nextCampaignIndex, anchor: .center) }
                            }
                        }
                    }
                    .panel()

                    LevelCard(index: selected)
                        .frame(width: portrait ? nil : (narrow ? 230 : 270))
                        .frame(maxWidth: portrait ? .infinity : nil)
                        .frame(height: hinge.isOpen && portrait ? max(200, lower - 19) : nil)
                }
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 12)
            }
        }
        .onAppear { selected = store.nextCampaignIndex }
    }
}

private struct LevelNode: View {
    let index: Int
    let stars: Int
    let locked: Bool
    let selected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 2) {
                ZStack {
                    FloatingIslandShape()
                        .fill(LinearGradient(colors: locked ? [Color(hex: 0x4A5470), Color(hex: 0x2A3150)]
                                                            : [Palette.turquoise, Color(hex: 0x3D3A6B)],
                                             startPoint: .top, endPoint: .bottom))
                        .frame(width: 84, height: 66)
                        .overlay(FloatingIslandShape().stroke(selected ? Palette.gold : Color.white.opacity(0.3), lineWidth: selected ? 3 : 1)
                            .frame(width: 84, height: 66))
                    Group {
                        if locked {
                            Image(systemName: "lock.fill").font(.system(size: 18, weight: .bold))
                        } else {
                            Text("\(index + 1)").font(.rounded(22, .heavy))
                        }
                    }
                    .foregroundStyle(.white)
                    .offset(y: -18)
                }
                HStack(spacing: 2) {
                    ForEach(0..<3, id: \.self) { i in
                        Image(systemName: i < stars ? "star.fill" : "star")
                            .font(.system(size: 13, weight: .bold))
                            .foregroundStyle(i < stars ? Palette.gold : Color.white.opacity(0.35))
                    }
                }
            }
            .scaleEffect(selected ? 1.12 : 1)
            .frame(width: 100, height: 100)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

private struct LevelCard: View {
    let index: Int
    @EnvironmentObject private var router: AppRouter
    @EnvironmentObject private var store: ProgressStore

    var body: some View {
        let level = LevelCatalog.campaign[index]
        let locked = index >= store.data.unlocked
        VStack(alignment: .leading, spacing: 8) {
            Text(L("NIVEAU %lld", index + 1))
                .font(.rounded(13)).tracking(2).foregroundStyle(Palette.turquoise)
            Text(level.name)
                .font(.rounded(22, .heavy)).foregroundStyle(.white)
                .fixedSize(horizontal: false, vertical: true)
            Text(level.objective)
                .font(.rounded(15, .medium)).foregroundStyle(.white.opacity(0.85))
                .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 4) {
                Text("Difficulté").font(.rounded(13, .semibold)).foregroundStyle(.white.opacity(0.7))
                ForEach(0..<5, id: \.self) { i in
                    Image(systemName: "flame.fill")
                        .font(.system(size: 12))
                        .foregroundStyle(i < level.difficulty ? Palette.coral : Color.white.opacity(0.2))
                }
            }
            Label(level.lesson, systemImage: "lightbulb.fill")
                .font(.rounded(13, .semibold)).foregroundStyle(Palette.gold)
            Label(L("Décor : %@", L(level.theme.name)), systemImage: "cloud.sun.fill")
                .font(.rounded(13, .semibold)).foregroundStyle(.white.opacity(0.7))
            Label(L("À raser : %@", L(CastleStyle.enemy[level.castleStyle % CastleStyle.enemy.count].name)),
                  systemImage: "building.columns.fill")
                .font(.rounded(13, .semibold)).foregroundStyle(Palette.coral)
            Label(L("%lld vagues · record %lld", level.waves.count, store.data.bestScores[index] ?? 0), systemImage: "trophy.fill")
                .font(.rounded(13, .semibold)).foregroundStyle(.white.opacity(0.7))
            Spacer(minLength: 0)
            Button {
                router.play(.new(.campaign(index)))
            } label: {
                Label(locked ? L("Verrouillé") : L("Jouer"), systemImage: locked ? "lock.fill" : "play.fill")
            }
            .buttonStyle(BastionButtonStyle(kind: .primary, height: 52))
            .disabled(locked)
        }
        .padding(16)
        .frame(maxHeight: .infinity, alignment: .topLeading)
        .panel()
    }
}
