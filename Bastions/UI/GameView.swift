import SpriteKit
import SwiftUI

/// Possède la session et sa scène pour toute la durée d'une partie.
final class GameController: ObservableObject {
    let session: GameSession
    let scene: GameScene

    init(launch: GameLaunch) {
        let store = ProgressStore.shared
        switch launch {
        case .resume:
            if let saved = store.data.savedGame {
                session = GameSession(mode: saved.mode, store: store, saved: saved)
            } else {
                session = GameSession(mode: .campaign(store.nextCampaignIndex), store: store)
            }
        case .new(let mode):
            session = GameSession(mode: mode, store: store)
        }
        scene = GameScene(session: session)
        #if DEBUG
        startDemoIfRequested()
        #endif
    }

    #if DEBUG
    /// `-debugDemo` : ferme l'enceinte, lance le siège et tire automatiquement, pour les captures d'écran.
    /// `-debugDemoFull` enchaîne aussi les choix d'amélioration jusqu'à la fin de la partie.
    private func startDemoIfRequested() {
        let arguments = ProcessInfo.processInfo.arguments
        let full = arguments.contains("-debugDemoFull")
        guard full || arguments.contains("-debugDemo") else { return }
        // `-debugWave <n>` : commence directement à la vague n (pour voir une fin de niveau).
        if let index = arguments.firstIndex(of: "-debugWave"), arguments.indices.contains(index + 1),
           let wave = Int(arguments[index + 1]) {
            session.waveIndex = wave - 1
        }
        Timer.scheduledTimer(withTimeInterval: 0.6, repeats: true) { [weak self] timer in
            guard let self else {
                timer.invalidate()
                return
            }
            let session = self.session
            if session.isBuilding, session.secondsLeft > 0 {
                // Avec `-debugDemoPlace`, passe d'abord par les vraies commandes du joueur
                // (pose, annulation, rotation), puis comble directement ce qui reste ouvert.
                let gaps = session.level.ringCells().filter { session.land.contains($0) && session.walls[$0] == nil }
                if arguments.contains("-debugDemoPlace") {
                    if let first = gaps.first, session.place(at: first) {
                        session.undo()
                        session.rotate()
                    }
                    for cell in gaps where session.walls[cell] == nil {
                        session.place(at: cell)
                    }
                }
                for cell in gaps where session.walls[cell] == nil {
                    session.walls[cell] = session.upgrades.wallMaxHP
                }
                session.recomputeTerritory()
                session.finishBuilding()
            } else if session.phase == .siege, let enemy = session.enemies.first {
                if session.selectedCannon == nil, let cannon = session.cannons.first {
                    session.selectCannon(cannon.id)
                }
                // Vise en amont du vent, comme le ferait un joueur attentif.
                let origin = session.cannons.first(where: { $0.id == session.selectedCannon })?.cell.center ?? .zero
                let flight = session.ballistics(from: origin, aim: enemy.pos).duration
                session.setTarget(CGPoint(x: enemy.pos.x - session.wind.dx * flight, y: enemy.pos.y - session.wind.dy * flight))
                session.fire()
            } else if full, session.phase == .upgradeChoice, let choice = session.upgradeChoices.first {
                session.chooseUpgrade(choice)
            }
        }
    }
    #endif
}

struct GameView: View {
    @StateObject private var controller: GameController

    init(launch: GameLaunch) {
        _controller = StateObject(wrappedValue: GameController(launch: launch))
    }

    var body: some View {
        GameScreen(scene: controller.scene, session: controller.session)
    }
}

/// Agrandissement de l'interface sur les grands écrans (iPad, iPhone Duo déplié) : elle est mise
/// en page dans un cadre de 600 pt de haut, puis agrandie d'un seul bloc. Les iPhone restent à 1.
enum UIScale {
    static func factor(for size: CGSize) -> CGFloat {
        // Portrait : l'interface est mise en page sur 620 pt de large.
        let base = size.height > size.width ? max(1, size.width / 620)
                                            : (size.height > 600 ? size.height / 600 : 1)
        // Option d'accessibilité : toute l'interface grossit de 15 %.
        return base * ((ProgressStore.shared.data.settings.largeUI ?? false) ? 1.15 : 1)
    }
}

private struct GameScreen: View {
    let scene: GameScene
    @ObservedObject var session: GameSession
    @EnvironmentObject private var router: AppRouter
    @EnvironmentObject private var store: ProgressStore
    @Environment(\.scenePhase) private var scenePhase
    @State private var bannerShown = false

    var body: some View {
        GeometryReader { geo in
            let scale = UIScale.factor(for: geo.size)
            let virtual = CGSize(width: geo.size.width / scale, height: geo.size.height / scale)
            let narrow = virtual.width < 760
            // En portrait, les commandes passent sous le plateau : `panelWidth` vaut alors 0
            // et la hauteur du bandeau est donnée par `GameScreen.portraitPanel`.
            let portrait = geo.size.height > geo.size.width
            let panelWidth: CGFloat = portrait ? 0 : (narrow ? 134 : 152)
            ZStack {
                // La scène garde sa pleine résolution : seule l'interface est agrandie.
                SpriteView(scene: scene, preferredFramesPerSecond: 60)
                    .ignoresSafeArea()
                hud(virtual: virtual, narrow: narrow, panelWidth: panelWidth, portrait: portrait)
                    .environment(\.isNarrow, narrow)
                    .frame(width: virtual.width, height: virtual.height)
                    .scaleEffect(scale)
            }
            .frame(width: geo.size.width, height: geo.size.height)
            .animation(.easeInOut(duration: 0.25), value: session.paused)
            .animation(.easeInOut(duration: 0.25), value: session.phase)
            .animation(.easeInOut(duration: 0.25), value: session.tutorial)
            .animation(.spring(response: 0.4, dampingFraction: 0.75), value: bannerShown)
            .onAppear { applyInsets(geo, panelWidth, narrow, scale) }
            .onChange(of: geo.size) { _, _ in applyInsets(geo, panelWidth, narrow, scale) }
            .onChange(of: geo.safeAreaInsets) { _, _ in applyInsets(geo, panelWidth, narrow, scale) }
            .onChange(of: scale) { _, _ in applyInsets(geo, panelWidth, narrow, scale) }
        }
        .task(id: session.banner?.id) {
            guard session.banner != nil else { return }
            bannerShown = true
            try? await Task.sleep(nanoseconds: 1_700_000_000)
            bannerShown = false
        }
        .onChange(of: scenePhase) { _, phase in
            if phase != .active && session.result == nil { session.paused = true }
        }
    }

    @ViewBuilder
    private func hud(virtual: CGSize, narrow: Bool, panelWidth: CGFloat, portrait: Bool) -> some View {
        ZStack {
            VStack(spacing: 8) {
                TopBar(session: session, narrow: narrow)
                if portrait {
                    Spacer(minLength: 0)
                    SidePanel(session: session, portrait: true)
                        .frame(height: GameScreen.portraitPanel)
                } else {
                    HStack(alignment: .top, spacing: 0) {
                        Spacer(minLength: 0)
                        SidePanel(session: session)
                            .frame(width: panelWidth)
                    }
                }
            }
            .padding(.horizontal, 8)
            .padding(.top, 6)
            .padding(.bottom, 4)

            if let step = session.tutorial {
                VStack {
                    Spacer()
                    HStack {
                        Label(step.text, systemImage: "hand.tap.fill")
                            .font(.rounded(15, .semibold))
                            .foregroundStyle(.white)
                            .fixedSize(horizontal: false, vertical: true)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 10)
                            .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Palette.deep.opacity(0.95)))
                            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Palette.gold, lineWidth: 2))
                            .frame(maxWidth: 440, alignment: .leading)
                        Spacer(minLength: portrait ? 0 : panelWidth + 16)
                    }
                }
                .padding(10)
                .padding(.bottom, portrait ? GameScreen.portraitPanel + 6 : 0)
                .allowsHitTesting(false)
                .transition(.opacity)
                .id(step)
            }

            if bannerShown, let banner = session.banner, session.result == nil {
                VStack(spacing: 2) {
                    Text(banner.title).font(.rounded(30, .heavy)).foregroundStyle(Palette.gold)
                    Text(banner.subtitle).font(.rounded(16, .semibold)).foregroundStyle(.white)
                }
                .padding(.horizontal, 30)
                .padding(.vertical, 14)
                .panel(radius: 22)
                .offset(x: -panelWidth / 2, y: -virtual.height * (portrait ? 0.3 : 0.22))
                .allowsHitTesting(false)
                .transition(.scale(scale: 0.8).combined(with: .opacity))
            }

            if session.waitingForPartner {
                VStack(spacing: 8) {
                    ProgressView().tint(Palette.turquoise)
                    Text("Citadelle sauvée !").font(.rounded(24, .heavy)).foregroundStyle(Palette.gold)
                    Text("En attente de ton allié…").font(.rounded(15, .semibold)).foregroundStyle(.white)
                }
                .padding(24)
                .panel(radius: 22)
            }
            if session.phase == .upgradeChoice {
                UpgradeChoiceOverlay(session: session)
                    .transition(.opacity)
            }
            if session.paused && session.result == nil {
                PauseOverlay(session: session)
                    .transition(.opacity)
            }
            if let result = session.result {
                ResultOverlay(session: session, result: result)
                    .transition(.opacity.combined(with: .scale(scale: 0.95)))
            }
        }
    }

    static let portraitPanel: CGFloat = 216

    /// Indique à la scène la zone laissée libre par la barre du haut et le panneau de commandes.
    private func applyInsets(_ geo: GeometryProxy, _ panelWidth: CGFloat, _ narrow: Bool, _ scale: CGFloat) {
        let safe = geo.safeAreaInsets
        if geo.size.height > geo.size.width {
            scene.insets = UIEdgeInsets(
                top: safe.top + 58 * scale,
                left: safe.leading + 2,
                bottom: safe.bottom + (GameScreen.portraitPanel + 14) * scale,
                right: safe.trailing + 2
            )
            return
        }
        scene.insets = UIEdgeInsets(
            top: safe.top + 58 * scale,
            left: safe.leading + (narrow ? 2 : 8),
            bottom: safe.bottom + 6,
            right: safe.trailing + (panelWidth + (narrow ? 12 : 16)) * scale
        )
    }
}

// MARK: Barre du haut

private struct TopBar: View {
    @ObservedObject var session: GameSession
    var narrow = false

    private var phaseTitle: String {
        switch session.phase {
        case .build: return L("Construction")
        case .siege: return L("Siège")
        case .repair: return L("Réparation")
        case .upgradeChoice: return L("Amélioration")
        case .finished: return L("Terminé")
        }
    }

    private var waveText: String {
        if let total = session.totalWaves {
            return L("Vague %lld/%lld", min(session.waveIndex + 1, total), total)
        }
        return L("Vague %lld", session.waveIndex + 1)
    }

    var body: some View {
        HStack(spacing: narrow ? 8 : 12) {
            Button {
                AudioManager.shared.play(.tap)
                session.paused = true
            } label: {
                Image(systemName: "pause.fill").font(.system(size: 18, weight: .bold))
            }
            .accessibilityLabel(Text("Pause"))
            .buttonStyle(BastionButtonStyle(kind: .quiet, height: 44))
            .frame(width: 52)

            VStack(alignment: .leading, spacing: 0) {
                Text(phaseTitle).font(.rounded(narrow ? 14 : 16)).foregroundStyle(.white)
                Text(waveText).font(.rounded(13, .semibold)).foregroundStyle(.white.opacity(0.7))
            }
            .lineLimit(1)
            .fixedSize()

            HStack(spacing: 5) {
                Image(systemName: "timer")
                Text("\(session.secondsLeft) s").monospacedDigit()
            }
            .font(.rounded(narrow ? 16 : 18))
            .foregroundStyle(session.secondsLeft <= 5 ? Palette.coral : .white)
            .fixedSize()

            Spacer(minLength: 4)

            HStack(spacing: 6) {
                Image(systemName: session.shieldActive ? "shield.lefthalf.filled" : "diamond.fill")
                    .font(.system(size: 15, weight: .bold))
                    .foregroundStyle(Palette.turquoise)
                GeometryReader { bar in
                    ZStack(alignment: .leading) {
                        Capsule().fill(Color.white.opacity(0.15))
                        Capsule()
                            .fill(LinearGradient(colors: session.crystalHP > 35 ? [Palette.turquoise, Palette.violet] : [Palette.coral, Palette.gold],
                                                 startPoint: .leading, endPoint: .trailing))
                            .frame(width: max(6, bar.size.width * CGFloat(session.crystalHP) / CGFloat(GameSession.crystalMaxHP)))
                    }
                }
                .frame(width: narrow ? 54 : 96, height: 10)
                Text("\(session.crystalHP)").font(.rounded(16)).monospacedDigit().foregroundStyle(.white)
                    .fixedSize()
            }
            .animation(.easeOut(duration: 0.25), value: session.crystalHP)

            if session.mode.isMultiplayer && !session.mode.isShared {
                // Cristal de l'autre joueur : rival en duel, allié en alliance.
                HStack(spacing: 4) {
                    Image(systemName: session.mode.isDuel ? "figure.fencing" : "person.2.fill")
                        .font(.system(size: 14, weight: .bold))
                    Text("\(session.partnerCrystal)").monospacedDigit()
                }
                .font(.rounded(15))
                .foregroundStyle(session.mode.isDuel ? Palette.coral : Palette.gold)
                .fixedSize()
            }

            WindBadge(strength: session.windStrength, angle: session.windAngle, narrow: narrow)

            HStack(spacing: 5) {
                Image(systemName: "trophy.fill").foregroundStyle(Palette.gold)
                Text("\(session.score)").monospacedDigit().foregroundStyle(.white)
            }
            .font(.rounded(narrow ? 15 : 16))
            .fixedSize()
        }
        .padding(.horizontal, narrow ? 6 : 10)
        .frame(height: 48)
        .panel(radius: 16)
    }
}

private struct WindBadge: View {
    let strength: Int
    let angle: Double
    var narrow = false

    var body: some View {
        HStack(spacing: 5) {
            Image(systemName: "wind").foregroundStyle(Palette.mist)
            if strength == 0 {
                Text(narrow ? "0" : L("Calme"))
            } else {
                // SwiftUI a l'axe y vers le bas, d'où l'angle inversé par rapport au plateau.
                Image(systemName: "arrow.right")
                    .rotationEffect(.radians(-angle))
                    .foregroundStyle(Palette.gold)
                Text("\(strength)").monospacedDigit()
            }
        }
        .font(.rounded(15))
        .foregroundStyle(.white)
        .lineLimit(1)
        .fixedSize()
    }
}

// MARK: Panneau de commandes

private struct SidePanel: View {
    @ObservedObject var session: GameSession
    var portrait = false

    var body: some View {
        Group {
            if portrait {
                // Bandeau du bas : deux colonnes côte à côte.
                HStack(alignment: .top, spacing: 12) {
                    VStack(spacing: 8) {
                        if session.isBuilding { buildTop } else if session.phase == .siege { siegeTop }
                    }
                    .frame(maxWidth: .infinity)
                    VStack(spacing: 8) {
                        if session.isBuilding { buildBottom } else if session.phase == .siege { siegeBottom }
                    }
                    .frame(maxWidth: .infinity)
                }
            } else {
                VStack(spacing: 8) {
                    if session.isBuilding {
                        buildTop
                        buildBottom
                    } else if session.phase == .siege {
                        siegeTop
                        siegeBottom
                    }
                }
            }
        }
        .padding(8)
        .frame(maxWidth: portrait ? .infinity : nil, maxHeight: .infinity, alignment: .top)
        .panel(radius: 16)
        .opacity(session.isBuilding || session.phase == .siege ? 1 : 0)
    }

    private func slot(_ title: String, piece: Piece, active: Bool) -> some View {
        VStack(spacing: 3) {
            Text(title).font(.rounded(12, .semibold)).foregroundStyle(.white.opacity(0.75))
            PieceView(piece: piece, cell: 12, color: active ? Palette.turquoise : Palette.mist)
                .frame(width: 52, height: 40)
        }
        .frame(maxWidth: .infinity, minHeight: 62)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color.white.opacity(active ? 0.14 : 0.06)))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous)
            .strokeBorder(active ? Palette.turquoise : Color.white.opacity(0.15), lineWidth: active ? 2 : 1))
        .opacity(session.piecesLeft > 0 ? 1 : 0.35)
    }

    @ViewBuilder
    private var buildTop: some View {
        HStack(spacing: 8) {
            slot(L("Active"), piece: session.currentPiece, active: session.tool == .piece)
            Button {
                session.swapPieces()
            } label: {
                slot(L("Suivante"), piece: session.nextPiece, active: false)
            }
            .buttonStyle(.plain)
            .disabled(session.piecesLeft == 0)
        }
        HStack(spacing: 8) {
            Button {
                session.rotate()
            } label: {
                VStack(spacing: 1) {
                    Image(systemName: "rotate.right.fill").font(.system(size: 17, weight: .bold))
                    Text("Pivoter").font(.rounded(12)).fixedSize()
                }
            }
            .buttonStyle(BastionButtonStyle(kind: .secondary, height: 48))
            Button {
                session.undo()
            } label: {
                VStack(spacing: 1) {
                    Image(systemName: "arrow.uturn.backward").font(.system(size: 17, weight: .bold))
                    Text("Annuler").font(.rounded(12)).fixedSize()
                }
            }
            .buttonStyle(BastionButtonStyle(kind: .secondary, height: 48))
            .disabled(!session.canUndo || session.mode.isShared)
        }
        if session.phase == .repair {
            Button {
                AudioManager.shared.play(.tap)
                session.tool = session.tool == .hammer ? .piece : .hammer
            } label: {
                Label(L("Marteau ×%lld", session.repairCharges), systemImage: "hammer.fill").font(.rounded(15))
            }
            .buttonStyle(BastionButtonStyle(kind: session.tool == .hammer ? .primary : .secondary, height: 44))
            .disabled(session.repairCharges == 0)
        }
    }

    @ViewBuilder
    private var buildBottom: some View {
        VStack(spacing: 2) {
            Label(L("Pièces : %lld", session.piecesLeft), systemImage: "shippingbox.fill")
                .foregroundStyle(session.piecesLeft > 0 ? Color.white : Palette.coral)
            Label(session.enclosed ? L("Enceinte fermée") : L("Enceinte ouverte"),
                  systemImage: session.enclosed ? "checkmark.shield.fill" : "exclamationmark.triangle.fill")
                .foregroundStyle(session.enclosed ? Palette.turquoise : Palette.coral)
        }
        .font(.rounded(13))
        .lineLimit(1)
        .minimumScaleFactor(0.8)
        Spacer(minLength: 0)
        Button {
            AudioManager.shared.play(.tap)
            session.finishBuilding()
        } label: {
            Label("Terminer", systemImage: "checkmark")
        }
        .buttonStyle(BastionButtonStyle(kind: .primary, height: 50))
        // En citadelle commune, seul l'hôte décide de lancer le siège.
        .disabled(session.isReplica)
    }

    @ViewBuilder
    private var siegeTop: some View {
        Label(L("Ennemis : %lld", session.enemiesRemaining), systemImage: "flag.fill")
            .font(.rounded(14))
            .foregroundStyle(Palette.coral)
        Text("Canons").font(.rounded(12, .semibold)).foregroundStyle(.white.opacity(0.75))
        LazyVGrid(columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible())], spacing: 8) {
            ForEach(session.cannonStates) { cannon in
                let selected = session.selectedCannon == cannon.id
                Button {
                    session.selectCannon(cannon.id)
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: !cannon.armed ? "lock.fill" : (cannon.alive ? "scope" : "xmark"))
                        Text("\(cannon.id + 1)")
                    }
                    .font(.rounded(16))
                    .foregroundStyle(!cannon.armed ? Color.white.opacity(0.4)
                        : (cannon.alive ? (cannon.ready ? Palette.turquoise : Color.white.opacity(0.5)) : Palette.coral))
                }
                .buttonStyle(BastionButtonStyle(kind: selected ? .secondary : .quiet, height: 44))
                .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder(selected ? Palette.turquoise : .clear, lineWidth: 2))
                .disabled(!cannon.alive || !cannon.armed)
                .accessibilityLabel(Text(L("Canon %lld", cannon.id + 1)))
                .accessibilityValue(Text(!cannon.armed ? L("Verrouillé") : (cannon.ready ? L("Prêt") : L("Recharge"))))
            }
        }
    }

    @ViewBuilder
    private var siegeBottom: some View {
        VStack(spacing: 2) {
            if session.hasTarget {
                Text(L("Puissance %lld %%", session.aimPower))
                Text(L("Angle %lld°", session.aimAngle))
            } else {
                Text(session.selectedCannon == nil ? L("Touche un canon") : L("Touche une cible"))
                    .foregroundStyle(Palette.gold)
            }
        }
        .font(.rounded(14))
        .foregroundStyle(.white)
        .frame(minHeight: 38)
        Spacer(minLength: 0)
        if case .alliance = session.mode {
            Button {
                session.sendSupport()
            } label: {
                Label(L("Renfort ×%lld", session.supportCharges), systemImage: "shield.lefthalf.filled").font(.rounded(14))
            }
            .buttonStyle(BastionButtonStyle(kind: .secondary, height: 44))
            .disabled(session.supportCharges == 0)
        }
        Button {
            session.fire()
        } label: {
            Label("FEU", systemImage: "flame.fill").font(.rounded(22, .heavy))
        }
        .buttonStyle(BastionButtonStyle(kind: .danger, height: 66))
        .disabled(!session.canFire)
    }
}
