import SwiftUI

struct AchievementsView: View {
    @EnvironmentObject private var router: AppRouter
    @EnvironmentObject private var store: ProgressStore
    @Environment(\.isNarrow) private var narrow

    var body: some View {
        let owned = Set(store.data.achievements ?? [])
        ZStack {
            SkyBackground()
            VStack(spacing: 10) {
                ScreenHeader(title: L("Succès"), trailing: "\(owned.count)/\(Achievement.all.count)",
                             trailingIcon: "trophy.fill", trailingTint: Palette.gold) { router.go(.menu) }
                ScrollView {
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: narrow ? 2 : 3), spacing: 10) {
                        ForEach(Achievement.all) { achievement in
                            AchievementRow(achievement: achievement, earned: owned.contains(achievement.id))
                        }
                    }
                    Text(L("Chaque succès rapporte %lld éclats.", Achievement.reward))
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

struct AchievementRow: View {
    let achievement: Achievement
    let earned: Bool

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: earned ? achievement.icon : "lock.fill")
                .font(.system(size: 20, weight: .bold))
                .foregroundStyle(earned ? Palette.gold : Color.white.opacity(0.35))
                .frame(width: 30)
            VStack(alignment: .leading, spacing: 1) {
                Text(achievement.title).font(.rounded(15)).foregroundStyle(.white)
                Text(achievement.detail)
                    .font(.rounded(13, .medium))
                    .foregroundStyle(.white.opacity(0.75))
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .padding(10)
        .frame(maxWidth: .infinity, minHeight: 64, alignment: .leading)
        .panel(radius: 14)
        .opacity(earned ? 1 : 0.7)
        .accessibilityElement(children: .combine)
        .accessibilityValue(Text(earned ? L("Obtenu") : L("Verrouillé")))
    }
}
