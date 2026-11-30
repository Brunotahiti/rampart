import GameKit
import UIKit

/// Classements Game Center, strictement facultatifs : rien n'est demandé au joueur tant qu'il
/// n'a pas activé l'option dans les réglages. Les identifiants de classement doivent être créés
/// à l'identique dans App Store Connect.
final class GameCenter: NSObject, ObservableObject, GKGameCenterControllerDelegate {
    static let shared = GameCenter()
    static let survivalBoard = "bastions.survie"
    static let dailyBoard = "bastions.defi"

    @Published private(set) var isAuthenticated = false

    private var enabled: Bool { ProgressStore.shared.data.settings.gameCenter ?? false }

    private var topController: UIViewController? {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        var controller = scenes.compactMap { $0.keyWindow }.first?.rootViewController
        while let presented = controller?.presentedViewController {
            controller = presented
        }
        return controller
    }

    func authenticateIfEnabled() {
        guard enabled else { return }
        GKLocalPlayer.local.authenticateHandler = { [weak self] controller, _ in
            if let controller {
                self?.topController?.present(controller, animated: true)
            }
            DispatchQueue.main.async {
                self?.isAuthenticated = GKLocalPlayer.local.isAuthenticated
            }
        }
    }

    func submit(_ score: Int, to board: String) {
        guard enabled, GKLocalPlayer.local.isAuthenticated, score > 0 else { return }
        GKLeaderboard.submitScore(score, context: 0, player: GKLocalPlayer.local, leaderboardIDs: [board]) { _ in }
    }

    /// Les identifiants « bastions.<succès> » doivent exister dans App Store Connect.
    func report(_ achievementID: String) {
        guard enabled, GKLocalPlayer.local.isAuthenticated else { return }
        let achievement = GKAchievement(identifier: "bastions.\(achievementID)")
        achievement.percentComplete = 100
        achievement.showsCompletionBanner = false
        GKAchievement.report([achievement]) { _ in }
    }

    func showLeaderboards() {
        guard GKLocalPlayer.local.isAuthenticated else {
            authenticateIfEnabled()
            return
        }
        let controller = GKGameCenterViewController(state: .leaderboards)
        controller.gameCenterDelegate = self
        topController?.present(controller, animated: true)
    }

    func gameCenterViewControllerDidFinish(_ gameCenterViewController: GKGameCenterViewController) {
        gameCenterViewController.dismiss(animated: true)
    }
}
