import CoreGraphics
import Foundation
import GameKit
import MultipeerConnectivity
import UIKit

/// Messages échangés entre les deux appareils. Chaque joueur simule sa propre citadelle :
/// seuls ces quelques événements circulent, ce qui rend la partie tolérante aux coupures.
enum NetMessage: Codable {
    /// `kind` : 0 duel, 1 alliance, 2 citadelle commune.
    case start(kind: Int, seed: UInt64)
    case status(crystal: Int, score: Int)
    case attack(EnemyKind)
    case support
    case defeated
    case cleared
    case leave
    case rematch
    // Citadelle commune : l'hôte diffuse l'état, l'invité envoie ses actions.
    case snapshot(Data)
    case place([Cell])
    case hammer(Cell)
    case fire(Int, CGPoint)
    case result(Bool, Int)
}

/// Liaison de proximité entre deux appareils (Bluetooth ou Wi-Fi pair à pair, choisi par iOS).
/// Aucun serveur, aucun compte : l'un crée la partie, l'autre la rejoint.
final class MultiplayerService: NSObject, ObservableObject {
    static let shared = MultiplayerService()

    enum State: Equatable {
        case idle, searching, connected
    }

    @Published private(set) var state = State.idle
    @Published private(set) var isHost = false

    /// Reçoit le lancement de partie (écran d'attente), puis les messages de jeu (session).
    var onStart: ((Int, UInt64) -> Void)?
    /// Revanche : chacun la demande, la partie repart quand les deux sont d'accord.
    @Published private(set) var localRematch = false
    @Published private(set) var remoteRematch = false
    private(set) var lastKind = 0
    private var match: GKMatch?
    var onMessage: ((NetMessage) -> Void)?
    var onDisconnect: (() -> Void)?

    private let serviceType = "bastions-duo"
    // Nom neutre : le nom de l'appareil contient souvent le prénom de son propriétaire.
    private let peerID = MCPeerID(displayName: "Bastion-\(Int.random(in: 100...999))")
    private var session: MCSession?
    private var advertiser: MCNearbyServiceAdvertiser?
    private var browser: MCNearbyServiceBrowser?

    private func makeSession() -> MCSession {
        let session = MCSession(peer: peerID, securityIdentity: nil, encryptionPreference: .required)
        session.delegate = self
        self.session = session
        return session
    }

    func host() {
        stop()
        isHost = true
        _ = makeSession()
        let advertiser = MCNearbyServiceAdvertiser(peer: peerID, discoveryInfo: nil, serviceType: serviceType)
        advertiser.delegate = self
        advertiser.startAdvertisingPeer()
        self.advertiser = advertiser
        state = .searching
    }

    func join() {
        stop()
        isHost = false
        _ = makeSession()
        let browser = MCNearbyServiceBrowser(peer: peerID, serviceType: serviceType)
        browser.delegate = self
        browser.startBrowsingForPeers()
        self.browser = browser
        state = .searching
    }

    func stop() {
        advertiser?.stopAdvertisingPeer()
        browser?.stopBrowsingForPeers()
        advertiser = nil
        browser = nil
        session?.delegate = nil
        session?.disconnect()
        session = nil
        match?.delegate = nil
        match?.disconnect()
        match = nil
        localRematch = false
        remoteRematch = false
        onMessage = nil
        onDisconnect = nil
        state = .idle
    }

    /// Prévient l'autre joueur avant de couper, pour qu'il ne reste pas à attendre.
    func leave() {
        guard state != .idle else { return }
        send(.leave)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { [weak self] in self?.stop() }
    }

    func send(_ message: NetMessage) {
        guard let data = try? JSONEncoder().encode(message) else { return }
        if let match {
            try? match.sendData(toAllPlayers: data, with: .reliable)
        } else if let session, !session.connectedPeers.isEmpty {
            try? session.send(data, toPeers: session.connectedPeers, with: .reliable)
        }
    }

    static func mode(kind: Int, seed: UInt64) -> GameMode {
        switch kind {
        case 1: return .alliance(seed)
        case 2: return .shared(seed)
        default: return .duel(seed)
        }
    }

    /// L'hôte tire la graine et lance la partie sur les deux appareils.
    func launch(kind: Int) {
        guard isHost, state == .connected else { return }
        let seed = UInt64.random(in: 1...UInt64(UInt32.max))
        lastKind = kind
        localRematch = false
        remoteRematch = false
        send(.start(kind: kind, seed: seed))
        onStart?(kind, seed)
    }

    func requestRematch() {
        guard state == .connected, !localRematch else { return }
        localRematch = true
        send(.rematch)
        if remoteRematch { launch(kind: lastKind) }
    }

    private func receive(_ data: Data) {
        guard let message = try? JSONDecoder().decode(NetMessage.self, from: data) else { return }
        DispatchQueue.main.async {
            switch message {
            case .start(let kind, let seed):
                self.lastKind = kind
                self.localRematch = false
                self.remoteRematch = false
                self.onStart?(kind, seed)
            case .rematch:
                self.remoteRematch = true
                if self.localRematch { self.launch(kind: self.lastKind) }
            default:
                self.onMessage?(message)
            }
        }
    }

    private func didConnect() {
        advertiser?.stopAdvertisingPeer()
        browser?.stopBrowsingForPeers()
        state = .connected
    }

    private func didDisconnect() {
        guard state == .connected else { return }
        state = .idle
        onDisconnect?()
    }

    // MARK: En ligne, par Game Center

    /// Ouvre la recherche d'adversaire de Game Center. Nécessite un compte Game Center
    /// connecté et l'app déclarée dans App Store Connect.
    func findOnlineMatch() {
        guard GKLocalPlayer.local.isAuthenticated else {
            GameCenter.shared.authenticateIfEnabled()
            return
        }
        stop()
        let request = GKMatchRequest()
        request.minPlayers = 2
        request.maxPlayers = 2
        guard let controller = GKMatchmakerViewController(matchRequest: request) else { return }
        controller.matchmakerDelegate = self
        state = .searching
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        scenes.compactMap { $0.keyWindow }.first?.rootViewController?.present(controller, animated: true)
    }
}

extension MultiplayerService: GKMatchmakerViewControllerDelegate, GKMatchDelegate {
    func matchmakerViewControllerWasCancelled(_ viewController: GKMatchmakerViewController) {
        viewController.dismiss(animated: true)
        state = .idle
    }

    func matchmakerViewController(_ viewController: GKMatchmakerViewController, didFailWithError error: Error) {
        viewController.dismiss(animated: true)
        state = .idle
    }

    func matchmakerViewController(_ viewController: GKMatchmakerViewController, didFind match: GKMatch) {
        viewController.dismiss(animated: true)
        self.match = match
        match.delegate = self
        // Sans hôte désigné par Game Center, on en choisit un de façon identique des deux côtés.
        let remote = match.players.first?.gamePlayerID ?? ""
        isHost = GKLocalPlayer.local.gamePlayerID < remote
        didConnect()
    }

    func match(_ match: GKMatch, didReceive data: Data, fromRemotePlayer player: GKPlayer) {
        receive(data)
    }

    func match(_ match: GKMatch, player: GKPlayer, didChange state: GKPlayerConnectionState) {
        if state == .disconnected {
            DispatchQueue.main.async { self.didDisconnect() }
        }
    }
}

extension MultiplayerService: MCSessionDelegate {
    func session(_ session: MCSession, peer peerID: MCPeerID, didChange newState: MCSessionState) {
        DispatchQueue.main.async {
            guard session === self.session else { return }
            switch newState {
            case .connected:
                self.didConnect()
            case .notConnected:
                self.didDisconnect()
            default:
                break
            }
        }
    }

    func session(_ session: MCSession, didReceive data: Data, fromPeer peerID: MCPeerID) {
        receive(data)
    }

    func session(_ session: MCSession, didReceive stream: InputStream, withName streamName: String, fromPeer peerID: MCPeerID) {}
    func session(_ session: MCSession, didStartReceivingResourceWithName resourceName: String, fromPeer peerID: MCPeerID, with progress: Progress) {}
    func session(_ session: MCSession, didFinishReceivingResourceWithName resourceName: String, fromPeer peerID: MCPeerID, at localURL: URL?, withError error: Error?) {}
}

extension MultiplayerService: MCNearbyServiceAdvertiserDelegate {
    func advertiser(_ advertiser: MCNearbyServiceAdvertiser, didReceiveInvitationFromPeer peerID: MCPeerID,
                    withContext context: Data?, invitationHandler: @escaping (Bool, MCSession?) -> Void) {
        // L'hôte a explicitement ouvert une partie : il accepte le premier joueur, et lui seul.
        let free = session?.connectedPeers.isEmpty ?? false
        invitationHandler(free, free ? session : nil)
    }
}

extension MultiplayerService: MCNearbyServiceBrowserDelegate {
    func browser(_ browser: MCNearbyServiceBrowser, foundPeer peerID: MCPeerID, withDiscoveryInfo info: [String: String]?) {
        guard let session, session.connectedPeers.isEmpty else { return }
        browser.invitePeer(peerID, to: session, withContext: nil, timeout: 20)
    }

    func browser(_ browser: MCNearbyServiceBrowser, lostPeer peerID: MCPeerID) {}
}
