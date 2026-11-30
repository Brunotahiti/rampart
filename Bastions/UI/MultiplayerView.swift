import SwiftUI

/// Salle d'attente du mode deux joueurs : choix du mode, création ou recherche d'une partie.
struct MultiplayerView: View {
    @EnvironmentObject private var router: AppRouter
    @ObservedObject private var net = MultiplayerService.shared
    @Environment(\.isNarrow) private var narrow
    @State private var alliance = false

    private var status: String {
        switch net.state {
        case .idle: return L("Les deux appareils doivent être proches, Bluetooth ou Wi-Fi activé.")
        case .searching: return net.isHost ? L("En attente d’un second joueur…") : L("Recherche d’une partie à proximité…")
        case .connected: return net.isHost ? L("Joueur connecté. À toi de lancer la partie.") : L("Connecté. L’hôte va lancer la partie…")
        }
    }

    var body: some View {
        ZStack {
            SkyBackground()
            VStack(spacing: 10) {
                ScreenHeader(title: L("Deux joueurs")) {
                    net.stop()
                    router.go(.menu)
                }
                HStack(alignment: .top, spacing: 14) {
                    VStack(spacing: 10) {
                        modeCard(title: L("Duel — 1 contre 1"), icon: "figure.fencing",
                                 text: L("Chacun défend sa citadelle. Chaque engin que tu détruis part attaquer ton adversaire. Le dernier cristal debout l’emporte."),
                                 selected: !alliance) { alliance = false }
                        modeCard(title: L("Alliance — 2 contre l’ordinateur"), icon: "person.2.fill",
                                 text: L("Cinq vagues à repousser, chacun sa citadelle. Tous les trois engins détruits, envoie un renfort à ton allié. Si un cristal tombe, c’est perdu pour les deux."),
                                 selected: alliance) { alliance = true }
                    }
                    .disabled(net.state != .idle)
                    .frame(maxWidth: .infinity)

                    VStack(spacing: 10) {
                        if net.state != .idle {
                            ProgressView().tint(Palette.turquoise).opacity(net.state == .searching ? 1 : 0)
                        }
                        Text(status)
                            .font(.rounded(15, .semibold))
                            .foregroundStyle(.white)
                            .multilineTextAlignment(.center)
                            .fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: 0)
                        switch net.state {
                        case .idle:
                            Button { net.host() } label: { Label("Créer une partie", systemImage: "antenna.radiowaves.left.and.right") }
                                .buttonStyle(BastionButtonStyle(kind: .primary, height: 50))
                            Button { net.join() } label: { Label("Rejoindre", systemImage: "magnifyingglass") }
                                .buttonStyle(BastionButtonStyle(kind: .secondary, height: 50))
                        case .searching:
                            Button { net.stop() } label: { Label("Arrêter", systemImage: "xmark") }
                                .buttonStyle(BastionButtonStyle(kind: .quiet, height: 46))
                        case .connected:
                            if net.isHost {
                                Button { launch() } label: { Label("Lancer la partie", systemImage: "play.fill") }
                                    .buttonStyle(BastionButtonStyle(kind: .primary, height: 54))
                            }
                            Button { net.leave() } label: { Label("Se déconnecter", systemImage: "xmark") }
                                .buttonStyle(BastionButtonStyle(kind: .quiet, height: 46))
                        }
                    }
                    .padding(14)
                    .frame(width: narrow ? 220 : 270)
                    .frame(maxHeight: .infinity)
                    .panel()
                }
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 12)
        }
        .onAppear {
            net.onStart = { alliance, seed in
                router.play(.new(alliance ? .alliance(seed) : .duel(seed)))
            }
            #if DEBUG
            applyDebugArguments()
            #endif
        }
    }

    private func launch() {
        let seed = UInt64.random(in: 1...UInt64(UInt32.max))
        net.send(.start(alliance: alliance, seed: seed))
        router.play(.new(alliance ? .alliance(seed) : .duel(seed)))
    }

    private func modeCard(title: String, icon: String, text: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: icon)
                    .font(.system(size: 24, weight: .bold))
                    .foregroundStyle(selected ? Palette.gold : Palette.mist)
                    .frame(width: 34)
                VStack(alignment: .leading, spacing: 3) {
                    Text(title).font(.rounded(17)).foregroundStyle(.white)
                    Text(text)
                        .font(.rounded(13, .medium))
                        .foregroundStyle(.white.opacity(0.85))
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .panel()
            .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous)
                .strokeBorder(selected ? Palette.gold : .clear, lineWidth: 2))
            .contentShape(Rectangle())
        }
        .buttonStyle(PressScaleStyle())
    }

    #if DEBUG
    /// `-debugMP host-duel | host-alliance | join` : mise en relation automatique, pour les essais.
    private func applyDebugArguments() {
        let arguments = ProcessInfo.processInfo.arguments
        guard let index = arguments.firstIndex(of: "-debugMP"), arguments.indices.contains(index + 1) else { return }
        switch arguments[index + 1] {
        case "join":
            net.join()
        case let role:
            alliance = role == "host-alliance"
            net.host()
            waitThenLaunch()
        }
    }

    private func waitThenLaunch() {
        DispatchQueue.main.asyncAfter(deadline: .now() + 1) {
            guard router.screen == .multiplayer else { return }
            if net.state == .connected { launch() } else { waitThenLaunch() }
        }
    }
    #endif
}
