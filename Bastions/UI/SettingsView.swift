import SwiftUI

/// Commandes de réglage, partagées par l'écran Réglages et le menu de pause.
struct SettingsControls: View {
    /// Version courte pour le menu de pause : son, vibrations et effets seulement.
    var compact = false
    @Environment(\.isNarrow) private var narrow
    @EnvironmentObject private var store: ProgressStore
    @State private var language = GameLanguage.current
    @State private var languageChanged = false

    var body: some View {
        VStack(spacing: 12) {
            slider(L("Musique"), icon: "music.note", value: $store.data.settings.musicVolume)
            slider(L("Effets sonores"), icon: "speaker.wave.2.fill", value: $store.data.settings.sfxVolume)
            Toggle(isOn: $store.data.settings.vibrations) {
                Label("Vibrations", systemImage: "iphone.radiowaves.left.and.right")
            }
            Toggle(isOn: $store.data.settings.reduceEffects) {
                Label("Réduire les effets visuels", systemImage: "sparkles")
            }
            if !compact {
            HStack(spacing: 12) {
                Label("Difficulté", systemImage: "flame.fill")
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                    .frame(width: narrow ? 138 : 170, alignment: .leading)
                Picker("Difficulté", selection: Binding(
                    get: { store.data.settings.difficulty ?? 1 },
                    set: { store.data.settings.difficulty = $0 }
                )) {
                    Text("Facile").tag(0)
                    Text("Normal").tag(1)
                    Text("Difficile").tag(2)
                }
                .pickerStyle(.segmented)
            }
            .frame(minHeight: 44)
            HStack(spacing: 12) {
                Label("Langue", systemImage: "globe")
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                    .frame(width: narrow ? 138 : 170, alignment: .leading)
                Picker("Langue", selection: $language) {
                    Text("Auto").tag("")
                    Text(verbatim: "English").tag("en")
                    Text(verbatim: "Français").tag("fr")
                }
                .pickerStyle(.segmented)
                .onChange(of: language) { _, choice in
                    GameLanguage.set(choice)
                    languageChanged = true
                }
            }
            .frame(minHeight: 44)
            if languageChanged {
                Text("La langue changera au prochain lancement du jeu.")
                    .font(.rounded(13, .medium))
                    .foregroundStyle(Palette.gold)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            Toggle(isOn: Binding(
                get: { store.data.settings.largeUI ?? false },
                set: { store.data.settings.largeUI = $0 }
            )) {
                Label("Interface agrandie", systemImage: "textformat.size")
            }
            Toggle(isOn: Binding(
                get: { store.data.settings.colorCues ?? false },
                set: { store.data.settings.colorCues = $0 }
            )) {
                Label("Repères visuels (daltonisme)", systemImage: "eye.fill")
            }
            Toggle(isOn: Binding(
                get: { store.data.settings.gameCenter ?? false },
                set: { enabled in
                    store.data.settings.gameCenter = enabled
                    if enabled { GameCenter.shared.authenticateIfEnabled() }
                }
            )) {
                Label("Classements Game Center", systemImage: "trophy.fill")
            }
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
                ScreenHeader(title: L("Réglages")) { router.go(.menu) }
                ScrollView {
                    VStack(spacing: 14) {
                        SettingsControls()
                            .padding(18)
                            .panel()
                        if store.data.settings.gameCenter ?? false {
                            Button {
                                GameCenter.shared.showLeaderboards()
                            } label: {
                                Label("Voir les classements", systemImage: "list.number")
                            }
                            .buttonStyle(BastionButtonStyle(kind: .secondary))
                        }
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
            Button("Ne rien effacer", role: .cancel) {}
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
        ("building.columns.fill", Palette.coral, "Château ennemi",
         "En face, un château ennemi tire sur le tien et déploie ses engins. Perce son rempart au canon, puis frappe le donjon : en campagne, le niveau est gagné quand le château est rasé. Pendant que tu répares, l’ennemi répare aussi et rebouche ses brèches. Un Colosse en vie rend le donjon intouchable."),
        ("lock.open.fill", Palette.turquoise, "Canons avancés",
         "Un canon situé hors du rempart ne tire que s’il est entouré de murs au début du siège. Bâtis une annexe autour de lui pour gagner de la puissance de feu."),
        ("wind", Palette.gold, "Vent",
         "La flèche indique le sens et la force du vent. Il dévie tes tirs : vise en amont pour compenser."),
        ("hammer.fill", Palette.gold, "Réparation",
         "Après chaque vague, choisis une amélioration, puis rebouche les brèches avec des pièces et répare les murs fissurés au marteau."),
        ("exclamationmark.triangle.fill", Palette.coral, "Ennemis",
         "La catapulte brise les murs, la baliste vise tes canons, le bélier fonce vers les brèches et le dirigeable bombarde l’arrière de l’enceinte."),
        ("bolt.shield.fill", Palette.coral, "Sapeurs et Colosse",
         "Le sapeur court se faire sauter contre ton rempart : abats-le avant. Le Colosse, forteresse volante, tire par salves et largue des béliers."),
        ("gamecontroller.fill", Palette.mist, "Manette et clavier",
         "Stick ou flèches pour le curseur, A ou Espace pour valider, X ou R pour pivoter, B ou Z pour annuler, R1 ou Tab pour changer de canon."),
        ("rectangle.split.1x2.fill", Palette.mist, "iPhone pliable",
         "Ouvert et tenu à la verticale, il affiche le plateau sur l’écran du haut et, sur celui du bas, les commandes et un poste d’observation : vent, engins en vue, vague à venir."),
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
                        Text(L(rule.2)).font(.rounded(17)).foregroundStyle(.white)
                        Text(L(rule.3))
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
                ScreenHeader(title: L("Aide")) { router.go(.menu) }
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
