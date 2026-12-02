import SwiftUI

private struct Dimmer: View {
    var body: some View {
        Color.black.opacity(0.6).ignoresSafeArea()
    }
}

struct UpgradeChoiceOverlay: View {
    @ObservedObject var session: GameSession
    @Environment(\.isNarrow) private var narrow

    var body: some View {
        ZStack {
            Dimmer()
            VStack(spacing: 14) {
                Text("Vague repoussée !")
                    .font(.rounded(narrow ? 24 : 28, .heavy)).foregroundStyle(Palette.gold)
                Text(session.isReplica ? L("L’hôte choisit une amélioration…") : L("Choisis une amélioration pour la suite de la partie"))
                    .font(.rounded(16, .semibold)).foregroundStyle(.white)
                HStack(spacing: narrow ? 8 : 12) {
                    ForEach(session.upgradeChoices) { kind in
                        Button {
                            session.chooseUpgrade(kind)
                        } label: {
                            VStack(spacing: 8) {
                                Image(systemName: kind.icon)
                                    .font(.system(size: 30, weight: .bold))
                                    .foregroundStyle(kind.tint)
                                Text(kind.title)
                                    .font(.rounded(narrow ? 15 : 17)).foregroundStyle(.white)
                                    .multilineTextAlignment(.center)
                                    .lineLimit(2)
                                    .minimumScaleFactor(0.8)
                                Text(kind.summary)
                                    .font(.rounded(13, .medium))
                                    .foregroundStyle(.white.opacity(0.85))
                                    .multilineTextAlignment(.center)
                                    .fixedSize(horizontal: false, vertical: true)
                                Text(L("Niveau %lld → %lld", session.upgrades[kind], session.upgrades[kind] + 1))
                                    .font(.rounded(13)).foregroundStyle(kind.tint)
                            }
                            .padding(narrow ? 9 : 14)
                            .frame(maxWidth: 230)
                            .frame(height: 210)
                            .panel()
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(PressScaleStyle())
                    }
                }
            }
            .padding(narrow ? 10 : 20)
        }
    }
}

struct PressScaleStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.95 : 1)
            .brightness(configuration.isPressed ? 0.08 : 0)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}

struct PauseOverlay: View {
    @ObservedObject var session: GameSession
    @EnvironmentObject private var router: AppRouter
    @Environment(\.isNarrow) private var narrow
    @State private var showHelp = false

    var body: some View {
        ZStack {
            Dimmer()
            if showHelp {
                VStack(spacing: 10) {
                    ScrollView {
                        HelpContent().padding(16)
                    }
                    Button("Retour") { showHelp = false }
                        .buttonStyle(BastionButtonStyle(kind: .primary, height: 46))
                        .frame(width: 200)
                        .padding(.bottom, 12)
                }
                .frame(maxWidth: 700)
                .panel()
                .padding(16)
            } else {
                AdaptiveStack(alignment: .top, spacing: 16) {
                    VStack(spacing: 10) {
                        Text("Pause").font(.rounded(28, .heavy)).foregroundStyle(.white)
                        Text(session.mode.title)
                            .font(.rounded(14, .semibold)).foregroundStyle(.white.opacity(0.7))
                        Button {
                            AudioManager.shared.play(.tap)
                            session.paused = false
                        } label: {
                            Label("Reprendre", systemImage: "play.fill")
                        }
                        .buttonStyle(BastionButtonStyle(kind: .primary, height: 50))
                        Button {
                            showHelp = true
                        } label: {
                            Label("Aide", systemImage: "questionmark.circle.fill")
                        }
                        .buttonStyle(BastionButtonStyle(kind: .secondary, height: 46))
                        if !session.mode.isMultiplayer {
                            Button {
                                router.play(.new(session.mode))
                            } label: {
                                Label("Recommencer", systemImage: "arrow.counterclockwise")
                            }
                            .buttonStyle(BastionButtonStyle(kind: .secondary, height: 46))
                        }
                        Button {
                            router.go(.menu)
                        } label: {
                            Label("Menu principal", systemImage: "house.fill")
                        }
                        .buttonStyle(BastionButtonStyle(kind: .quiet, height: 46))
                        Text(session.mode.isMultiplayer
                             ? L("À deux, la partie continue pendant ce menu.")
                             : L("La partie est sauvegardée : tu peux quitter et la reprendre exactement ici."))
                            .font(.rounded(12, .medium))
                            .foregroundStyle(.white.opacity(0.6))
                            .multilineTextAlignment(.center)
                    }
                    .frame(width: narrow ? 200 : 240)

                    VStack(alignment: .leading, spacing: 10) {
                        Text("Réglages").font(.rounded(20)).foregroundStyle(.white)
                        SettingsControls(compact: true)
                    }
                    .frame(maxWidth: 420)
                }
                .padding(narrow ? 12 : 18)
                .panel(radius: 22)
                .padding(narrow ? 6 : 12)
            }
        }
    }
}

struct ResultOverlay: View {
    @ObservedObject var session: GameSession
    let result: GameResult
    @EnvironmentObject private var router: AppRouter
    @ObservedObject private var net = MultiplayerService.shared
    @Environment(\.isNarrow) private var narrow
    @State private var starsShown = 0
    /// Tirée une fois : la variante du sous-titre ne change pas quand la vue se redessine.
    @State private var quip = Int.random(in: 0..<1000)

    private var title: String {
        if session.mode == .survival { return L("Citadelle tombée") }
        return result.victory ? L("Victoire !") : L("Défaite")
    }

    private var subtitle: String {
        let waves = result.wavesCleared
        if session.mode == .survival {
            return Quips.pick([L("Vagues repoussées : %lld", waves),
                               L("Vagues repoussées : %lld. Les Bricolos vont faire la sieste.", waves),
                               L("Vagues repoussées : %lld. Pas mal pour des amateurs.", waves)], seed: quip)
        }
        if session.mode.isMultiplayer && !result.victory && result.crystalPercent > 0 {
            return Quips.pick([L("La citadelle alliée est tombée."),
                               L("La citadelle alliée est tombée. Elle avait oublié de fermer la porte.")], seed: quip)
        }
        if case .duel = session.mode, result.victory {
            return Quips.pick([L("Ton adversaire est tombé."), L("Ton adversaire est tombé. Sans rancune !"),
                               L("Ton adversaire est tombé. Il s’en remettra.")], seed: quip)
        }
        if session.razeToWin, result.victory {
            return Quips.pick([L("Le château ennemi est rasé."),
                               L("Le château ennemi est rasé. Les Ronchons cherchent un nouveau logement."),
                               L("Le château ennemi est rasé. Il ne reste que la casserole du chef.")], seed: quip)
        }
        if result.victory {
            return Quips.pick([L("Le cristal est sauvé."), L("Les Ronchons rentrent chez leur maman."),
                               L("Cristal sauvé. Les Bricolos réclament une prime."),
                               L("Les Ronchons sont partis bouder ailleurs.")], seed: quip)
        }
        return Quips.pick([L("Le cristal s’est éteint."), L("Le cristal s’est éteint. Quelqu’un a pensé à le recharger ?"),
                           L("Les Ronchons dansent sur ton rempart."),
                           L("Le cristal s’est éteint. Les Bricolos sont inconsolables.")], seed: quip)
    }

    private var nextLevel: Int? {
        guard result.victory, case .campaign(let index) = session.mode,
              index + 1 < LevelCatalog.campaign.count else { return nil }
        return index + 1
    }

    var body: some View {
        ZStack {
            Dimmer()
            AdaptiveStack(spacing: 20) {
                VStack(spacing: 8) {
                    Text(title)
                        .font(.rounded(34, .heavy))
                        .foregroundStyle(result.victory ? Palette.gold : Palette.coral)
                    Text(subtitle).font(.rounded(16, .semibold)).foregroundStyle(.white)
                    if result.victory && result.stars > 0 {
                        HStack(spacing: 8) {
                            ForEach(0..<3, id: \.self) { i in
                                Image(systemName: i < result.stars ? "star.fill" : "star")
                                    .font(.system(size: 38, weight: .bold))
                                    .foregroundStyle(i < result.stars ? Palette.gold : Color.white.opacity(0.25))
                                    .scaleEffect(i < starsShown || i >= result.stars ? 1 : 0.2)
                                    .opacity(i < starsShown || i >= result.stars ? 1 : 0)
                            }
                        }
                        .padding(.top, 4)
                    }
                    Text("\(result.score)")
                        .font(.rounded(44, .heavy)).monospacedDigit().foregroundStyle(.white)
                    CreatureDance(victory: result.victory)
                    if result.isBest {
                        Label("Nouveau record !", systemImage: "trophy.fill")
                            .font(.rounded(15)).foregroundStyle(Palette.gold)
                    } else if !session.mode.isMultiplayer {
                        Text(L("Record : %lld", result.best))
                            .font(.rounded(14, .semibold)).foregroundStyle(.white.opacity(0.7))
                    }
                }
                .frame(maxWidth: .infinity)

                VStack(spacing: 10) {
                    VStack(alignment: .leading, spacing: 6) {
                        row("flag.fill", L("Vagues repoussées"), "\(result.wavesCleared)", Palette.coral)
                        row("scope", L("Engins détruits"), "\(result.enemiesDestroyed)", Palette.turquoise)
                        row("diamond.fill", L("État du cristal"), "\(result.crystalPercent) %", Palette.violet)
                        row("sparkles", L("Récompense"), L("+%lld éclats", result.shards), Palette.gold)
                    }
                    .padding(.bottom, 4)
                    if let next = nextLevel {
                        Button {
                            router.play(.new(.campaign(next)))
                        } label: {
                            Label("Niveau suivant", systemImage: "forward.fill")
                        }
                        .buttonStyle(BastionButtonStyle(kind: .primary, height: 50))
                    }
                    if session.mode.isMultiplayer {
                        if net.state == .connected {
                            Button {
                                net.requestRematch()
                            } label: {
                                Label(net.localRematch ? L("En attente de l’autre joueur…") : L("Revanche"),
                                      systemImage: "arrow.triangle.2.circlepath")
                            }
                            .buttonStyle(BastionButtonStyle(kind: .primary, height: 46))
                            .disabled(net.localRematch)
                            if net.remoteRematch && !net.localRematch {
                                Text("L’autre joueur propose une revanche.")
                                    .font(.rounded(13, .semibold)).foregroundStyle(Palette.gold)
                            }
                        }
                        Button {
                            router.go(.multiplayer)
                        } label: {
                            Label("Nouvelle partie à deux", systemImage: "person.2.fill")
                        }
                        .buttonStyle(BastionButtonStyle(kind: net.state == .connected ? .secondary : .primary, height: 46))
                    } else {
                        Button {
                            router.play(.new(session.mode))
                        } label: {
                            Label("Rejouer", systemImage: "arrow.counterclockwise")
                        }
                        .buttonStyle(BastionButtonStyle(kind: nextLevel == nil ? .primary : .secondary, height: 46))
                    }
                    HStack(spacing: 8) {
                        Button {
                            router.go(.menu)
                        } label: {
                            Label("Menu", systemImage: "house.fill")
                        }
                        .buttonStyle(BastionButtonStyle(kind: .quiet, height: 44))
                        ShareLink(item: L("J’ai marqué %lld points dans Bastions : L’Ère des sièges. Fais mieux !", result.score)) {
                            Label("Partager", systemImage: "square.and.arrow.up")
                        }
                        .buttonStyle(BastionButtonStyle(kind: .quiet, height: 44))
                    }
                }
                .frame(width: narrow ? 236 : 280)
            }
            .padding(narrow ? 14 : 22)
            .frame(maxWidth: 680)
            .panel(radius: 24)
            .padding(12)
        }
        .onAppear {
            for i in 0..<result.stars {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.35 + Double(i) * 0.3) {
                    withAnimation(.spring(response: 0.35, dampingFraction: 0.55)) { starsShown = i + 1 }
                    AudioManager.shared.play(.repair)
                    Haptics.light()
                }
            }
        }
    }

    private func row(_ icon: String, _ label: String, _ value: String, _ tint: Color) -> some View {
        HStack(spacing: 8) {
            Image(systemName: icon).foregroundStyle(tint).frame(width: 22)
            Text(label).foregroundStyle(.white.opacity(0.8))
            Spacer(minLength: 6)
            Text(value).foregroundStyle(.white).monospacedDigit()
        }
        .font(.rounded(15, .semibold))
    }
}
