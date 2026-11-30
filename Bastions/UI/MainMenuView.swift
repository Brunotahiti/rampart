import SwiftUI

struct MainMenuView: View {
    @EnvironmentObject private var router: AppRouter
    @EnvironmentObject private var store: ProgressStore

    private var playSubtitle: String {
        if let saved = store.data.savedGame {
            return "Reprendre : \(saved.mode.title)"
        }
        return GameMode.campaign(store.nextCampaignIndex).title
    }

    var body: some View {
        GeometryReader { geo in
            let large = geo.size.height > 600
            ZStack {
                SkyBackground()
                HStack(spacing: large ? 60 : (geo.size.width < 760 ? 12 : 28)) {
                    VStack(spacing: 16) {
                        LogoView(scale: large ? 1.5 : (geo.size.width < 760 ? 0.72 : 0.95))
                        HStack(spacing: 10) {
                            ShardChip(text: geo.size.width < 760 ? "\(store.data.shards)" : "\(store.data.shards) éclats")
                            HStack(spacing: 6) {
                                Image(systemName: "star.fill").font(.system(size: 15, weight: .bold)).foregroundStyle(Palette.gold)
                                Text("\(store.totalStars)/\(LevelCatalog.campaign.count * 3)")
                                    .font(.rounded(17)).foregroundStyle(.white)
                                    .lineLimit(1).fixedSize()
                            }
                            .padding(.horizontal, 14)
                            .frame(height: 40)
                            .panel(radius: 20)
                        }
                    }
                    .frame(maxWidth: .infinity)

                    VStack(spacing: 10) {
                        Button {
                            if store.data.savedGame != nil {
                                router.play(.resume)
                            } else {
                                router.play(.new(.campaign(store.nextCampaignIndex)))
                            }
                        } label: {
                            VStack(spacing: 2) {
                                Label("Jouer", systemImage: "play.fill").font(.rounded(22, .heavy))
                                Text(playSubtitle).font(.rounded(13, .semibold)).opacity(0.75)
                            }
                        }
                        .buttonStyle(BastionButtonStyle(kind: .primary, height: large ? 76 : 62))

                        LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible())], spacing: 10) {
                            MenuTile(icon: "map.fill", title: "Campagne",
                                     subtitle: "\(min(store.data.unlocked, LevelCatalog.campaign.count))/\(LevelCatalog.campaign.count) niveaux",
                                     tint: Palette.turquoise) { router.go(.campaign) }
                            MenuTile(icon: "infinity", title: "Survie",
                                     subtitle: "Record : \(store.data.survivalBest)",
                                     tint: Palette.coral) { router.play(.new(.survival)) }
                            MenuTile(icon: "calendar", title: "Défi du jour",
                                     subtitle: "Aujourd’hui : \(store.data.dailyBest[LevelCatalog.todayKey()] ?? 0)",
                                     tint: Palette.gold) { router.play(.new(.daily(LevelCatalog.todayKey()))) }
                            MenuTile(icon: "arrow.up.circle.fill", title: "Améliorations",
                                     subtitle: "Renforce ta citadelle",
                                     tint: Palette.violet) { router.go(.upgrades) }
                            MenuTile(icon: "gearshape.fill", title: "Réglages",
                                     subtitle: "Son, vibrations, effets",
                                     tint: Palette.mist) { router.go(.settings) }
                            MenuTile(icon: "questionmark.circle.fill", title: "Aide",
                                     subtitle: "Règles du jeu",
                                     tint: Palette.mist) { router.go(.help) }
                        }
                    }
                    .frame(width: min(geo.size.width * (geo.size.width < 760 ? 0.56 : 0.5), 520))
                }
                .padding(.horizontal, 24)
                .padding(.vertical, 12)
            }
        }
    }
}

struct MenuTile: View {
    @Environment(\.isNarrow) private var narrow
    let icon: String
    let title: String
    let subtitle: String
    var tint: Color
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 10) {
                Image(systemName: icon)
                    .font(.system(size: 20, weight: .bold))
                    .foregroundStyle(tint)
                    .frame(width: 28)
                VStack(alignment: .leading, spacing: 1) {
                    Text(title).font(.rounded(16))
                    // En fenêtre étroite, le sous-titre ne tient pas sans devenir illisible.
                    if !narrow {
                        Text(subtitle).font(.rounded(13, .medium)).opacity(0.7)
                    }
                }
                Spacer(minLength: 0)
            }
        }
        .buttonStyle(BastionButtonStyle(kind: .secondary, height: 56))
    }
}
