import SwiftUI

enum GameLaunch: Hashable {
    case new(GameMode)
    case resume
}

enum Screen: Equatable {
    case splash, menu, campaign, upgrades, settings, help, multiplayer, achievements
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

/// Le portrait n'est autorisé que sur les grands écrans (iPhone Duo déplié, iPad) :
/// sur un iPhone classique, le plateau y serait trop petit pour être jouable.
final class AppDelegate: NSObject, UIApplicationDelegate {
    func application(_ application: UIApplication, supportedInterfaceOrientationsFor window: UIWindow?) -> UIInterfaceOrientationMask {
        let bounds = window?.windowScene?.screen.bounds ?? UIScreen.main.bounds
        return min(bounds.width, bounds.height) >= 600 ? .all : .landscape
    }
}

@main
struct BastionsApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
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
                #if DEBUG
                .modifier(DuoDebugFrame())
                #endif
                .background(HingeWatcher().frame(width: 0, height: 0))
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
    @EnvironmentObject private var store: ProgressStore

    var body: some View {
        GeometryReader { geo in
            // Les menus sont agrandis d'un bloc sur les grands écrans ; l'écran de jeu gère
            // lui-même son interface pour laisser la scène en pleine résolution.
            let scale = isInGame ? 1 : UIScale.factor(for: geo.size)
            content
                .environment(\.isNarrow, geo.size.width / scale < 760)
                .environment(\.isPortrait, geo.size.height > geo.size.width)
                .frame(width: geo.size.width / scale, height: geo.size.height / scale)
                .scaleEffect(scale)
                .frame(width: geo.size.width, height: geo.size.height)
        }
        .overlay(alignment: .top) { achievementToast }
        .animation(.spring(response: 0.4, dampingFraction: 0.8), value: store.freshAchievements.first?.id)
        .task {
            GameCenter.shared.authenticateIfEnabled()
            // Lancement et revanche arrivent ici, quel que soit l'écran affiché.
            MultiplayerService.shared.onStart = { kind, seed in
                router.play(.new(MultiplayerService.mode(kind: kind, seed: seed)))
            }
        }
        #if DEBUG
        .onAppear(perform: applyDebugArguments)
        #endif
    }

    /// Annonce d'un succès tout juste obtenu ; elle s'efface seule après trois secondes.
    @ViewBuilder
    private var achievementToast: some View {
        if let achievement = store.freshAchievements.first {
            HStack(spacing: 10) {
                Image(systemName: achievement.icon).font(.system(size: 20, weight: .bold)).foregroundStyle(Palette.gold)
                VStack(alignment: .leading, spacing: 0) {
                    Text(L("Succès : %@", achievement.title)).font(.rounded(15)).foregroundStyle(.white)
                    Text(L("+%lld éclats", Achievement.reward)).font(.rounded(13, .semibold)).foregroundStyle(Palette.turquoise)
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
            .panel(radius: 16)
            .padding(.top, 8)
            .transition(.move(edge: .top).combined(with: .opacity))
            .allowsHitTesting(false)
            .task(id: achievement.id) {
                AudioManager.shared.play(.upgrade)
                try? await Task.sleep(nanoseconds: 3_000_000_000)
                if store.freshAchievements.first?.id == achievement.id { store.freshAchievements.removeFirst() }
            }
        }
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
            case .achievements:
                AchievementsView().transition(.opacity.combined(with: .move(edge: .trailing)))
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
        case "achievements": router.screen = .achievements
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
