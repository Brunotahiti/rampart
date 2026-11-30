import SwiftUI

/// Commandes de réglage, partagées par l'écran Réglages et le menu de pause.
struct SettingsControls: View {
    @Environment(\.isNarrow) private var narrow
    @EnvironmentObject private var store: ProgressStore

    var body: some View {
        VStack(spacing: 12) {
            slider("Musique", icon: "music.note", value: $store.data.settings.musicVolume)
            slider("Effets sonores", icon: "speaker.wave.2.fill", value: $store.data.settings.sfxVolume)
            Toggle(isOn: $store.data.settings.vibrations) {
                Label("Vibrations", systemImage: "iphone.radiowaves.left.and.right")
            }
            Toggle(isOn: $store.data.settings.reduceEffects) {
                Label("Réduire les effets visuels", systemImage: "sparkles")
            }
        }
        .font(.rounded(16, .semibold))
        .foregroundStyle(.white)
        .tint(Palette.turquoise)
    }

    private func slider(_ title: String, icon: String, value: Binding<Double>) -> some View {
        HStack(spacing: 12) {
            Label(title, systemImage: icon)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .frame(width: narrow ? 138 : 170, alignment: .leading)
            Slider(value: value, in: 0...1)
            Text("\(Int((value.wrappedValue * 100).rounded())) %")
                .frame(width: 54, alignment: .trailing)
                .monospacedDigit()
        }
        .frame(minHeight: 44)
    }
}

struct SettingsView: View {
    @EnvironmentObject private var router: AppRouter
    @EnvironmentObject private var store: ProgressStore
    @State private var confirmReset = false

    var body: some View {
        ZStack {
            SkyBackground()
            VStack(spacing: 10) {
                ScreenHeader(title: "Réglages") { router.go(.menu) }
                ScrollView {
                    VStack(spacing: 14) {
                        SettingsControls()
                            .padding(18)
                            .panel()
                        HStack(spacing: 12) {
                            Button {
                                store.data.tutorialDone = false
                                router.play(.new(.campaign(0)))
                            } label: {
                                Label("Rejouer le tutoriel", systemImage: "graduationcap.fill")
                            }
                            .buttonStyle(BastionButtonStyle(kind: .secondary))
                            Button {
                                confirmReset = true
                            } label: {
                                Label("Effacer la progression", systemImage: "trash.fill")
                            }
                            .buttonStyle(BastionButtonStyle(kind: .danger))
                        }
                    }
                    .frame(maxWidth: 640)
                    .frame(maxWidth: .infinity)
                }
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 12)
        }
        .confirmationDialog("Effacer toute la progression ?", isPresented: $confirmReset, titleVisibility: .visible) {
            Button("Effacer", role: .destructive) { store.resetProgress() }
            Button("Annuler", role: .cancel) {}
        } message: {
            Text("Niveaux, étoiles, scores et améliorations seront remis à zéro. Les réglages sont conservés.")
        }
    }
}

struct HelpContent: View {
    private let rules: [(String, Color, String, String)] = [
        ("square.grid.3x3.fill", Palette.mist, "Construction",
         "Touche une case pour poser la pièce active. « Pivoter » la tourne, « Annuler » reprend le dernier coup. Le cristal doit être entouré d’une enceinte fermée."),
        ("scope", Palette.turquoise, "Siège",
         "Touche un canon, puis une cible : la courbe en pointillés montre où tombera l’obus, vent compris. Touche « FEU » pour tirer."),
        ("wind", Palette.gold, "Vent",
         "La flèche indique le sens et la force du vent. Il dévie tes tirs : vise en amont pour compenser."),
        ("hammer.fill", Palette.gold, "Réparation",
         "Après chaque vague, choisis une amélioration, puis rebouche les brèches avec des pièces et répare les murs fissurés au marteau."),
        ("exclamationmark.triangle.fill", Palette.coral, "Ennemis",
         "La catapulte brise les murs, la baliste vise tes canons, le bélier fonce vers les brèches et le dirigeable bombarde l’arrière de l’enceinte."),
        ("diamond.fill", Palette.turquoise, "Défaite",
         "Une brèche expose le cristal aux tirs. S’il tombe à zéro, la citadelle est perdue.")
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            ForEach(rules, id: \.2) { rule in
                HStack(alignment: .top, spacing: 12) {
                    Image(systemName: rule.0)
                        .font(.system(size: 20, weight: .bold))
                        .foregroundStyle(rule.1)
                        .frame(width: 30)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(rule.2).font(.rounded(17)).foregroundStyle(.white)
                        Text(rule.3)
                            .font(.rounded(15, .medium))
                            .foregroundStyle(.white.opacity(0.85))
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
        }
    }
}

struct HelpView: View {
    @EnvironmentObject private var router: AppRouter

    var body: some View {
        ZStack {
            SkyBackground()
            VStack(spacing: 10) {
                ScreenHeader(title: "Aide") { router.go(.menu) }
                ScrollView {
                    HelpContent()
                        .padding(18)
                        .frame(maxWidth: 760, alignment: .leading)
                        .panel()
                        .frame(maxWidth: .infinity)
                }
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 12)
        }
    }
}
