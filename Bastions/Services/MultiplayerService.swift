import Foundation
import MultipeerConnectivity

/// Messages échangés entre les deux appareils. Chaque joueur simule sa propre citadelle :
/// seuls ces quelques événements circulent, ce qui rend la partie tolérante aux coupures.
enum NetMessage: Codable {
    case start(alliance: Bool, seed: UInt64)
    case status(crystal: Int, score: Int)
    case attack(EnemyKind)
    case support
    case defeated
    case cleared
    case leave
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
    var onStart: ((Bool, UInt64) -> Void)?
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
        guard let session, !session.connectedPeers.isEmpty,
              let data = try? JSONEncoder().encode(message) else { return }
        try? session.send(data, toPeers: session.connectedPeers, with: .reliable)
    }
}

extension MultiplayerService: MCSessionDelegate {
    func session(_ session: MCSession, peer peerID: MCPeerID, didChange newState: MCSessionState) {
        DispatchQueue.main.async {
            guard session === self.session else { return }
            switch newState {
            case .connected:
                // Une partie se joue à deux : on cesse d'être visible dès la connexion.
                self.advertiser?.stopAdvertisingPeer()
                self.browser?.stopBrowsingForPeers()
                self.state = .connected
            case .notConnected:
                if self.state == .connected {
                    self.state = .idle
                    self.onDisconnect?()
                }
            default:
                break
            }
        }
    }

    func session(_ session: MCSession, didReceive data: Data, fromPeer peerID: MCPeerID) {
        guard let message = try? JSONDecoder().decode(NetMessage.self, from: data) else { return }
        DispatchQueue.main.async {
            if case .start(let alliance, let seed) = message {
                self.onStart?(alliance, seed)
            } else {
                self.onMessage?(message)
            }
        }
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
