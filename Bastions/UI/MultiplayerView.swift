import SwiftUI

/// Salle d'attente du mode deux joueurs : choix du mode, création ou recherche d'une partie.
struct MultiplayerView: View {
    @EnvironmentObject private var router: AppRouter
    @EnvironmentObject private var store: ProgressStore
    @ObservedObject private var net = MultiplayerService.shared
    @Environment(\.isNarrow) private var narrow
    @Environment(\.isPortrait) private var portrait
    /// 0 duel, 1 alliance, 2 citadelle commune.
    @State private var kind = 0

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
                AdaptiveStack(alignment: .top, spacing: 14) {
                    ScrollView {
                        VStack(spacing: 8) {
                            modeCard(0, title: L("Duel — 1 contre 1"), icon: "figure.fencing",
                                     text: L("Chacun défend sa citadelle. Chaque engin que tu détruis part attaquer ton adversaire. Le dernier cristal debout l’emporte."))
                            modeCard(2, title: L("Citadelle commune — 2 contre l’ordinateur"), icon: "building.columns.fill",
                                     text: L("Un seul rempart, défendu à deux : chacun pose ses pièces et tire avec les mêmes canons. L’hôte règle le rythme."))
                            modeCard(1, title: L("Alliance — 2 contre l’ordinateur"), icon: "person.2.fill",
                                     text: L("Cinq vagues à repousser, chacun sa citadelle. Tous les trois engins détruits, envoie un renfort à ton allié. Si un cristal tombe, c’est perdu pour les deux."))
                        }
                    }
                    .disabled(net.state != .idle)
                    .frame(maxWidth: .infinity)

                    VStack(spacing: 8) {
                        if net.state == .searching {
                            ProgressView().tint(Palette.turquoise)
                        }
                        Text(status)
                            .font(.rounded(14, .semibold))
                            .foregroundStyle(.white)
                            .multilineTextAlignment(.center)
                            .fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: 0)
                        switch net.state {
                        case .idle:
                            Button { net.host() } label: { Label("Créer une partie", systemImage: "antenna.radiowaves.left.and.right") }
                                .buttonStyle(BastionButtonStyle(kind: .primary, height: 46))
                            Button { net.join() } label: { Label("Rejoindre", systemImage: "magnifyingglass") }
                                .buttonStyle(BastionButtonStyle(kind: .secondary, height: 46))
                            if store.data.settings.gameCenter ?? false {
                                Button { net.findOnlineMatch() } label: { Label("En ligne", systemImage: "globe") }
                                    .buttonStyle(BastionButtonStyle(kind: .quiet, height: 44))
                            }
                        case .searching:
                            Button { net.stop() } label: { Label("Arrêter", systemImage: "xmark") }
                                .buttonStyle(BastionButtonStyle(kind: .quiet, height: 46))
                        case .connected:
                            if net.isHost {
                                Button { net.launch(kind: kind) } label: { Label("Lancer la partie", systemImage: "play.fill") }
                                    .buttonStyle(BastionButtonStyle(kind: .primary, height: 54))
                            }
                            Button { net.leave() } label: { Label("Se déconnecter", systemImage: "xmark") }
                                .buttonStyle(BastionButtonStyle(kind: .quiet, height: 46))
                        }
                    }
                    .padding(12)
                    .frame(width: portrait ? nil : (narrow ? 210 : 260))
                    .frame(maxWidth: portrait ? .infinity : nil)
                    .frame(maxHeight: .infinity)
                    .panel()
                }
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 12)
        }
        #if DEBUG
        .onAppear(perform: applyDebugArguments)
        #endif
    }

    private func modeCard(_ value: Int, title: String, icon: String, text: String) -> some View {
        let selected = kind == value
        return Button {
            kind = value
        } label: {
            HStack(alignment: .top, spacing: 10) {
                Image(systemName: icon)
                    .font(.system(size: 22, weight: .bold))
                    .foregroundStyle(selected ? Palette.gold : Palette.mist)
                    .frame(width: 32)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.rounded(16)).foregroundStyle(.white)
                    Text(text)
                        .font(.rounded(13, .medium))
                        .foregroundStyle(.white.opacity(0.85))
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
            }
            .padding(10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .panel()
            .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous)
                .strokeBorder(selected ? Palette.gold : .clear, lineWidth: 2))
            .contentShape(Rectangle())
        }
        .buttonStyle(PressScaleStyle())
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    #if DEBUG
    /// `-debugMP host-duel | host-alliance | host-shared | join` : mise en relation automatique.
    private func applyDebugArguments() {
        let arguments = ProcessInfo.processInfo.arguments
        guard let index = arguments.firstIndex(of: "-debugMP"), arguments.indices.contains(index + 1) else { return }
        switch arguments[index + 1] {
        case "join":
            net.join()
        case let role:
            kind = role == "host-alliance" ? 1 : (role == "host-shared" ? 2 : 0)
            net.host()
            waitThenLaunch()
        }
    }

    private func waitThenLaunch() {
        DispatchQueue.main.asyncAfter(deadline: .now() + 1) {
            guard router.screen == .multiplayer else { return }
            if net.state == .connected { net.launch(kind: kind) } else { waitThenLaunch() }
        }
    }
    #endif
}
