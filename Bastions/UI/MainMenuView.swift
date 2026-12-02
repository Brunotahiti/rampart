import SwiftUI

struct MainMenuView: View {
    @EnvironmentObject private var router: AppRouter
    @EnvironmentObject private var store: ProgressStore
    @Environment(\.isPortrait) private var portrait

    private var playSubtitle: String {
        if let saved = store.data.savedGame {
            return L("Reprendre : %@", saved.mode.title)
        }
        return GameMode.campaign(store.nextCampaignIndex).title
    }

    var body: some View {
        GeometryReader { geo in
            // Grande mise en page : il faut la hauteur ET la largeur (un iPhone pliable ouvert
            // à l'horizontale est haut mais pas assez large : le menu débordait à droite).
            let large = geo.size.height > 640 && geo.size.width >= 1000 && !portrait
            ZStack {
                SkyBackground()
                AdaptiveStack(spacing: portrait ? 30 : (large ? 60 : (geo.size.width < 760 ? 12 : 28))) {
                    VStack(spacing: 16) {
                        LogoView(scale: portrait ? 1.25 : (large ? 1.5 : (geo.size.width < 760 ? 0.72 : 0.95)))
                        HStack(spacing: geo.size.width < 760 ? 5 : 10) {
                            ShardChip(text: geo.size.width < 760 ? "\(store.data.shards)" : L("%lld éclats", store.data.shards))
                            HStack(spacing: 6) {
                                Image(systemName: "star.fill").font(.system(size: 15, weight: .bold)).foregroundStyle(Palette.gold)
                                Text("\(store.totalStars)/\(LevelCatalog.campaign.count * 3)")
                                    .font(.rounded(17)).foregroundStyle(.white)
                                    .lineLimit(1).fixedSize()
                            }
                            .padding(.horizontal, 14)
                            .frame(height: 40)
                            .panel(radius: 20)
                            Button { router.go(.achievements) } label: {
                                Image(systemName: "trophy.fill")
                                    .font(.system(size: 15, weight: .heavy))
                                    .foregroundStyle(Palette.gold)
                                    .frame(width: 44, height: 40)
                                    .panel(radius: 20)
                                    .contentShape(Rectangle())
                            }
                            .buttonStyle(PressScaleStyle())
                            .accessibilityLabel(Text("Succès"))
                            Button { router.go(.help) } label: {
                                Image(systemName: "questionmark")
                                    .font(.system(size: 16, weight: .heavy))
                                    .foregroundStyle(.white)
                                    .frame(width: 44, height: 40)
                                    .panel(radius: 20)
                                    .contentShape(Rectangle())
                            }
                            .buttonStyle(PressScaleStyle())
                            .accessibilityLabel(Text("Aide"))
                        }
                    }
                    .frame(maxWidth: .infinity)
                    .layoutPriority(-1)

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
                            MenuTile(icon: "map.fill", title: L("Campagne"),
                                     subtitle: L("%lld/%lld niveaux", min(store.data.unlocked, LevelCatalog.campaign.count), LevelCatalog.campaign.count),
                                     tint: Palette.turquoise) { router.go(.campaign) }
                            MenuTile(icon: "infinity", title: L("Survie"),
                                     subtitle: L("Record : %lld", store.data.survivalBest),
                                     tint: Palette.coral) { router.play(.new(.survival)) }
                            MenuTile(icon: "calendar", title: L("Défi du jour"),
                                     subtitle: (store.data.dailyStreak ?? 0) > 1
                                        ? L("Série : %lld jours", store.data.dailyStreak ?? 0)
                                        : L("Aujourd’hui : %lld", store.data.dailyBest[LevelCatalog.todayKey()] ?? 0),
                                     tint: Palette.gold) { router.play(.new(.daily(LevelCatalog.todayKey()))) }
                            MenuTile(icon: "arrow.up.circle.fill", title: L("Améliorations"),
                                     subtitle: L("Renforce ta citadelle"),
                                     tint: Palette.violet) { router.go(.upgrades) }
                            MenuTile(icon: "gearshape.fill", title: L("Réglages"),
                                     subtitle: L("Son, vibrations, effets"),
                                     tint: Palette.mist) { router.go(.settings) }
                            MenuTile(icon: "person.2.fill", title: L("Deux joueurs"),
                                     subtitle: L("Duel ou alliance"),
                                     tint: Palette.coral) { router.go(.multiplayer) }
                        }
                    }
                    .frame(width: portrait ? min(geo.size.width - 48, 520) : min(geo.size.width * (geo.size.width < 760 ? 0.56 : 0.5), 520))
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
