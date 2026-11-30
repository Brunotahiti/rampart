import SwiftUI

enum GameLaunch: Hashable {
    case new(GameMode)
    case resume
}

enum Screen: Equatable {
    case splash, menu, campaign, upgrades, settings, help, multiplayer
    /// Le jeton force la recréation de l'écran de jeu à chaque nouvelle partie.
    case game(GameLaunch, Int)
}

final class AppRouter: ObservableObject {
    @Published var screen: Screen = .splash
    private var token = 0

    func go(_ screen: Screen) {
        AudioManager.shared.play(.tap)
        if case .game = screen {} else { AudioManager.shared.setTheme(.calm) }
        // Quitter le jeu ou la salle d'attente met fin à la liaison avec l'autre joueur.
        switch screen {
        case .game, .multiplayer: break
        default: MultiplayerService.shared.leave()
        }
        withAnimation(.easeInOut(duration: 0.3)) {
            self.screen = screen
        }
    }

    func play(_ launch: GameLaunch) {
        token += 1
        go(.game(launch, token))
    }
}

@main
struct BastionsApp: App {
    @StateObject private var router = AppRouter()
    @StateObject private var store = ProgressStore.shared
    @Environment(\.scenePhase) private var scenePhase

    init() {
        AudioManager.shared.start()
        #if DEBUG
        BalanceBot.runIfRequested()
        #endif
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(router)
                .environmentObject(store)
                .preferredColorScheme(.dark)
                .statusBarHidden()
                .persistentSystemOverlays(.hidden)
                .onChange(of: scenePhase) { _, phase in
                    if phase == .active { AudioManager.shared.resume() }
                }
        }
    }
}

struct RootView: View {
    @EnvironmentObject private var router: AppRouter

    var body: some View {
        GeometryReader { geo in
            // Les menus sont agrandis d'un bloc sur les grands écrans ; l'écran de jeu gère
            // lui-même son interface pour laisser la scène en pleine résolution.
            let scale = isInGame ? 1 : UIScale.factor(for: geo.size)
            content
                .environment(\.isNarrow, geo.size.width / scale < 760)
                .frame(width: geo.size.width / scale, height: geo.size.height / scale)
                .scaleEffect(scale)
                .frame(width: geo.size.width, height: geo.size.height)
        }
        .task { GameCenter.shared.authenticateIfEnabled() }
        #if DEBUG
        .onAppear(perform: applyDebugArguments)
        #endif
    }

    private var isInGame: Bool {
        if case .game = router.screen { return true }
        return false
    }

    private var content: some View {
        ZStack {
            Palette.night.ignoresSafeArea()
            switch router.screen {
            case .splash:
                SplashView().transition(.opacity)
            case .menu:
                MainMenuView().transition(.opacity)
            case .campaign:
                CampaignMapView().transition(.opacity.combined(with: .move(edge: .trailing)))
            case .upgrades:
                UpgradesView().transition(.opacity.combined(with: .move(edge: .trailing)))
            case .settings:
                SettingsView().transition(.opacity.combined(with: .move(edge: .trailing)))
            case .help:
                HelpView().transition(.opacity.combined(with: .move(edge: .trailing)))
            case .multiplayer:
                MultiplayerView().transition(.opacity.combined(with: .move(edge: .trailing)))
            case .game(let launch, let token):
                GameView(launch: launch).id(token).transition(.opacity)
            }
        }
    }

    #if DEBUG
    /// Raccourcis de développement : `-debugScreen campaign`, `-debugScreen level3`, etc.
    private func applyDebugArguments() {
        let arguments = ProcessInfo.processInfo.arguments
        guard let index = arguments.firstIndex(of: "-debugScreen"), arguments.indices.contains(index + 1) else { return }
        let name = arguments[index + 1]
        switch name {
        case "menu": router.screen = .menu
        case "campaign": router.screen = .campaign
        case "upgrades": router.screen = .upgrades
        case "settings": router.screen = .settings
        case "help": router.screen = .help
        case "multiplayer": router.screen = .multiplayer
        case "resume": router.screen = .game(.resume, 0)
        case "survival": router.screen = .game(.new(.survival), 0)
        case "daily": router.screen = .game(.new(.daily(LevelCatalog.todayKey())), 0)
        default:
            if name.hasPrefix("level"), let number = Int(name.dropFirst(5)) {
                router.screen = .game(.new(.campaign(number - 1)), 0)
            }
        }
    }
    #endif
}
