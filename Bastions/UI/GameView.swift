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
            } else if session.phase == .siege, let goal = session.enemies.first?.pos ?? session.castleAimPoint() {
                if session.selectedCannon == nil, let cannon = session.cannons.first {
                    session.selectCannon(cannon.id)
                }
                // Vise en amont du vent, comme le ferait un joueur attentif. Sans engin en vue,
                // c'est le château d'en face qui est bombardé.
                let origin = session.cannons.first(where: { $0.id == session.selectedCannon })?.cell.center ?? .zero
                let flight = session.ballistics(from: origin, aim: goal).duration
                session.setTarget(CGPoint(x: goal.x - session.wind.dx * flight, y: goal.y - session.wind.dy * flight))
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
            .overlay { EndingCinematic(session: controller.session) }
    }
}

/// Vidéo de fin : jouée en plein écran quand le dernier niveau de la campagne est gagné,
/// avant l'écran de résultat. Elle peut être passée, et n'apparaît pas si le fichier manque.
private struct EndingCinematic: View {
    @ObservedObject var session: GameSession
    @State private var dismissed = false

    private var url: URL? { Bundle.main.url(forResource: "fin", withExtension: "mp4") }

    private var isFinale: Bool {
        #if DEBUG
        // `-debugEnding` : montre la vidéo de fin sans avoir à gagner le dernier niveau.
        if ProcessInfo.processInfo.arguments.contains("-debugEnding") { return true }
        #endif
        guard session.result?.victory == true else { return false }
        return session.mode == .campaign(LevelCatalog.campaign.count - 1)
    }

    var body: some View {
        if isFinale, !dismissed, let url {
            ZStack {
                Color.black.ignoresSafeArea()
                IntroVideoPlayer(url: url) { close() }
                    .ignoresSafeArea()
                VStack {
                    Spacer()
                    Text("Les Colosses sont tombés. Le ciel est libre.")
                        .font(.rounded(20, .heavy))
                        .foregroundStyle(.white)
                        .multilineTextAlignment(.center)
                        .shadow(color: .black.opacity(0.8), radius: 6, y: 2)
                        .padding(.horizontal, 24)
                    HStack {
                        Spacer()
                        Button("Passer") { close() }
                            .buttonStyle(BastionButtonStyle(kind: .quiet, height: 44))
                            .frame(width: 120)
                    }
                }
                .padding(20)
            }
            .transition(.opacity)
        }
    }

    private func close() {
        withAnimation(.easeInOut(duration: 0.5)) { dismissed = true }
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
    @ObservedObject private var hinge = HingeMonitor.shared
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
            // Mode Duo : appareil pliable ouvert et tenu à la verticale. La pliure passe au milieu
            // de l'écran ; rien ne doit la chevaucher.
            let duo = hinge.isOpen && portrait
            let lowerHalf = GameScreen.lowerHalf(geo) / scale
            let deck = duo ? max(GameScreen.portraitPanel, lowerHalf - 10) : GameScreen.portraitPanel
            ZStack {
                // La scène garde sa pleine résolution : seule l'interface est agrandie.
                SpriteView(scene: scene, preferredFramesPerSecond: 60)
                    .ignoresSafeArea()
                hud(virtual: virtual, narrow: narrow, panelWidth: panelWidth, portrait: portrait,
                    duo: duo, deck: deck, lowerHalf: lowerHalf)
                    .environment(\.isNarrow, narrow)
                    .frame(width: virtual.width, height: virtual.height)
                    .scaleEffect(scale)
            }
            .frame(width: geo.size.width, height: geo.size.height)
            .animation(.easeInOut(duration: 0.25), value: session.paused)
            .animation(.easeInOut(duration: 0.25), value: session.phase)
            .animation(.easeInOut(duration: 0.25), value: session.tutorial)
            .animation(.spring(response: 0.4, dampingFraction: 0.75), value: bannerShown)
            .onAppear { applyInsets(geo, panelWidth, narrow, scale, deck) }
            .onChange(of: geo.size) { _, _ in applyInsets(geo, panelWidth, narrow, scale, deck) }
            .onChange(of: geo.safeAreaInsets) { _, _ in applyInsets(geo, panelWidth, narrow, scale, deck) }
            .onChange(of: scale) { _, _ in applyInsets(geo, panelWidth, narrow, scale, deck) }
            .onChange(of: deck) { _, _ in applyInsets(geo, panelWidth, narrow, scale, deck) }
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
    private func hud(virtual: CGSize, narrow: Bool, panelWidth: CGFloat, portrait: Bool,
                     duo: Bool, deck: CGFloat, lowerHalf: CGFloat) -> some View {
        ZStack {
            VStack(spacing: 8) {
                TopBar(session: session, narrow: narrow)
                if portrait {
                    Spacer(minLength: 0)
                    SidePanel(session: session, portrait: true, duo: duo)
                        .frame(height: deck)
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
                .padding(.bottom, portrait ? deck + 6 : 0)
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

            // En mode Duo, les fenêtres s'affichent sur l'écran du bas : le plateau reste visible.
            ZStack {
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
            .environment(\.isPortrait, duo ? false : portrait)
            .frame(height: duo ? lowerHalf : nil)
            .clipped()
            .frame(maxHeight: .infinity, alignment: .bottom)
        }
    }

    static let portraitPanel: CGFloat = 216

    /// Hauteur de l'écran du bas d'un appareil déplié, mesurée depuis le bas de la zone sûre.
    static func lowerHalf(_ geo: GeometryProxy) -> CGFloat {
        let safe = geo.safeAreaInsets
        return (geo.size.height + safe.top + safe.bottom) / 2 - safe.bottom
    }

    /// Indique à la scène la zone laissée libre par la barre du haut et le panneau de commandes.
    private func applyInsets(_ geo: GeometryProxy, _ panelWidth: CGFloat, _ narrow: Bool, _ scale: CGFloat, _ deck: CGFloat) {
        let safe = geo.safeAreaInsets
        if geo.size.height > geo.size.width {
            scene.insets = UIEdgeInsets(
                top: safe.top + 58 * scale,
                left: safe.leading + 2,
                bottom: safe.bottom + (deck + (hinge.isOpen ? 36 : 14)) * scale,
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
            if session.razeToWin && session.waveIndex >= total { return L("Assaut final") }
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

            // Donjon ennemi : cadenas tant que son enceinte (ou un Colosse) le protège.
            HStack(spacing: 5) {
                Image(systemName: session.keepHP > 0 && (session.castleEnclosed || session.keepGuarded)
                      ? "lock.shield.fill" : "building.columns.fill")
                    .font(.system(size: 15, weight: .bold))
                    .foregroundStyle(session.keepGuarded ? Palette.gold : Palette.coral)
                if !narrow {
                    GeometryReader { bar in
                        ZStack(alignment: .leading) {
                            Capsule().fill(Color.white.opacity(0.15))
                            Capsule().fill(Palette.coral)
                                .frame(width: max(session.keepHP > 0 ? 6 : 0,
                                                  bar.size.width * CGFloat(session.keepHP) / CGFloat(max(session.keepMaxHP, 1))))
                        }
                    }
                    .frame(width: 70, height: 10)
                }
                Text("\(session.keepHP)").font(.rounded(16)).monospacedDigit().foregroundStyle(.white)
                    .fixedSize()
            }
            .animation(.easeOut(duration: 0.25), value: session.keepHP)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text("Château ennemi"))
            .accessibilityValue(Text("\(session.keepHP)/\(session.keepMaxHP)"))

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
    var duo = false
    /// Sur l'écran du bas d'un appareil déplié, les commandes ont la place d'être plus grandes.
    private var k: CGFloat { duo ? 1.3 : 1 }

    var body: some View {
        if duo {
            // Écran du bas d'un appareil déplié : commandes à gauche, poste d'observation à droite.
            HStack(spacing: 10) {
                VStack(spacing: 8) {
                    if session.isBuilding {
                        buildTop
                        buildBottom
                    } else if session.phase == .siege {
                        siegeTop
                        siegeBottom
                    }
                }
                .padding(10)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                .panel(radius: 16)
                DuoIntel(session: session)
                    .padding(10)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                    .panel(radius: 16)
            }
            .opacity(session.isBuilding || session.phase == .siege ? 1 : 0)
        } else {
            standard
        }
    }

    private var standard: some View {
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
            PieceView(piece: piece, cell: 12 * k, color: active ? Palette.turquoise : Palette.mist)
                .frame(width: 52 * k, height: 40 * k)
        }
        .frame(maxWidth: .infinity, minHeight: 62 * k)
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
            .buttonStyle(BastionButtonStyle(kind: .secondary, height: 48 * k))
            Button {
                session.undo()
            } label: {
                VStack(spacing: 1) {
                    Image(systemName: "arrow.uturn.backward").font(.system(size: 17, weight: .bold))
                    Text("Annuler").font(.rounded(12)).fixedSize()
                }
            }
            .buttonStyle(BastionButtonStyle(kind: .secondary, height: 48 * k))
            .disabled(!session.canUndo || session.mode.isShared)
        }
        if session.phase == .repair {
            Button {
                AudioManager.shared.play(.tap)
                session.tool = session.tool == .hammer ? .piece : .hammer
            } label: {
                Label(L("Marteau ×%lld", session.repairCharges), systemImage: "hammer.fill").font(.rounded(15))
            }
            .buttonStyle(BastionButtonStyle(kind: session.tool == .hammer ? .primary : .secondary, height: 44 * k))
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
        .buttonStyle(BastionButtonStyle(kind: .primary, height: 50 * k))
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
                .buttonStyle(BastionButtonStyle(kind: selected ? .secondary : .quiet, height: 44 * k))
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
        .buttonStyle(BastionButtonStyle(kind: .danger, height: 66 * k))
        .disabled(!session.canFire)
    }
}

// MARK: Poste d'observation (mode Duo)

/// Second écran d'un appareil déplié : vent, engins en vue et état des défenses.
/// L'état du monde n'est pas publié image par image, d'où le rafraîchissement périodique.
private struct DuoIntel: View {
    @ObservedObject var session: GameSession

    var body: some View {
        TimelineView(.periodic(from: .now, by: 0.3)) { _ in
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 10) {
                    windDial
                    VStack(alignment: .leading, spacing: 1) {
                        Text("Poste d’observation").font(.rounded(15)).foregroundStyle(.white)
                        Text(windText).font(.rounded(13, .semibold)).foregroundStyle(Palette.gold)
                            .lineLimit(2).fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 0)
                }
                defenses
                Rectangle().fill(Color.white.opacity(0.12)).frame(height: 1)
                stronghold
                if session.phase == .siege {
                    sightings
                } else {
                    forecast
                }
                Spacer(minLength: 0)
                upgradeLevels
            }
        }
    }

    /// Niveau actuel des six améliorations (permanentes et gagnées pendant la partie).
    private var upgradeLevels: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Améliorations").font(.rounded(12, .semibold)).foregroundStyle(.white.opacity(0.75))
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 3), spacing: 6) {
                ForEach(UpgradeKind.allCases) { kind in
                    HStack(spacing: 5) {
                        Image(systemName: kind.icon).font(.system(size: 14, weight: .bold)).foregroundStyle(kind.tint)
                        Text("\(session.upgrades[kind])").font(.rounded(15)).monospacedDigit()
                            .foregroundStyle(session.upgrades[kind] > 0 ? Color.white : Color.white.opacity(0.4))
                    }
                    .frame(maxWidth: .infinity, minHeight: 34)
                    .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color.white.opacity(0.07)))
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(Text(kind.title))
                    .accessibilityValue(Text("\(session.upgrades[kind])"))
                }
            }
        }
    }

    private var windDial: some View {
        ZStack {
            Circle().fill(Color.white.opacity(0.08))
            Circle().strokeBorder(Color.white.opacity(0.25), lineWidth: 1.5)
            if session.phase == .siege, session.windStrength > 0 {
                // SwiftUI a l'axe y vers le bas, d'où l'angle inversé par rapport au plateau.
                Image(systemName: "location.north.fill")
                    .font(.system(size: 22, weight: .bold))
                    .foregroundStyle(Palette.gold)
                    .rotationEffect(.radians(.pi / 2 - session.windAngle))
            } else {
                Image(systemName: "wind").font(.system(size: 18, weight: .bold)).foregroundStyle(Palette.mist)
            }
        }
        .frame(width: 52, height: 52)
        .accessibilityHidden(true)
    }

    private var windText: String {
        if session.phase == .siege {
            return session.windStrength == 0 ? L("Vent : calme") : L("Vent : force %lld", session.windStrength)
        }
        let wind = session.level.wind
        let label = wind < 0.05 ? L("nul") : (wind < 0.5 ? L("faible") : (wind < 0.9 ? L("modéré") : L("fort")))
        let forecast = L("Vent prévu : %@", label)
        return session.level.windTurn > 0 ? forecast + " · " + L("Vent tournant") : forecast
    }

    private var defenses: some View {
        let maxHP = session.upgrades.wallMaxHP
        let cracked = session.walls.values.filter { $0 < maxHP }.count
        let ready = session.cannons.filter { $0.isUsable }.count
        return HStack(spacing: 12) {
            Label("\(session.walls.count - cracked)", systemImage: "square.grid.3x3.fill")
                .foregroundStyle(Palette.mist)
                .accessibilityLabel(Text(L("Murs intacts : %lld", session.walls.count - cracked)))
            Label("\(cracked)", systemImage: "bolt.fill")
                .foregroundStyle(cracked > 0 ? Palette.coral : Color.white.opacity(0.5))
                .accessibilityLabel(Text(L("Murs fissurés : %lld", cracked)))
            Label("\(ready)/\(session.cannons.count)", systemImage: "scope")
                .foregroundStyle(Palette.turquoise)
                .accessibilityLabel(Text(L("Canons prêts : %lld/%lld", ready, session.cannons.count)))
        }
        .font(.rounded(14))
        .monospacedDigit()
    }

    /// Château ennemi : résistance du donjon et état de son enceinte.
    @ViewBuilder
    private var stronghold: some View {
        let standing = session.keepHP > 0
        let status = !standing ? L("Rasé") : (session.keepGuarded ? L("Gardé par le Colosse")
                                              : (session.castleEnclosed ? L("Enceinte fermée") : L("Enceinte percée")))
        Text("Château ennemi").font(.rounded(12, .semibold)).foregroundStyle(.white.opacity(0.75))
        HStack(spacing: 6) {
            Image(systemName: standing && (session.castleEnclosed || session.keepGuarded) ? "lock.shield.fill" : "building.columns.fill")
                .font(.system(size: 13, weight: .bold)).foregroundStyle(Palette.coral).frame(width: 18)
            Text(status).font(.rounded(13, .semibold)).foregroundStyle(.white)
                .lineLimit(1).minimumScaleFactor(0.8)
            Spacer(minLength: 4)
            GeometryReader { bar in
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.white.opacity(0.15))
                    Capsule().fill(Palette.coral)
                        .frame(width: max(standing ? 4 : 0, bar.size.width * CGFloat(session.keepHP) / CGFloat(max(session.keepMaxHP, 1))))
                }
            }
            .frame(width: 64, height: 8)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("Château ennemi"))
        .accessibilityValue(Text(status))
    }

    @ViewBuilder
    private var sightings: some View {
        let shown = session.enemies.sorted { $0.id < $1.id }.prefix(6)
        let waiting = session.enemiesRemaining - session.enemies.count
        Text("Engins en vue").font(.rounded(12, .semibold)).foregroundStyle(.white.opacity(0.75))
        if shown.isEmpty {
            Text("Aucun engin en vue").font(.rounded(14, .semibold)).foregroundStyle(.white.opacity(0.6))
        }
        ForEach(Array(shown), id: \.id) { enemy in
            HStack(spacing: 6) {
                Image(systemName: DuoIntel.icon(enemy.kind))
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(enemy.armored ? Palette.gold : Palette.coral)
                    .frame(width: 18)
                Text(enemy.kind.name).font(.rounded(13, .semibold)).foregroundStyle(.white)
                    .lineLimit(1).minimumScaleFactor(0.8)
                if enemy.armored {
                    Image(systemName: "shield.fill").font(.system(size: 10)).foregroundStyle(Palette.gold)
                }
                Spacer(minLength: 4)
                GeometryReader { bar in
                    ZStack(alignment: .leading) {
                        Capsule().fill(Color.white.opacity(0.15))
                        Capsule().fill(Palette.coral)
                            .frame(width: max(4, bar.size.width * CGFloat(max(enemy.hp, 0)) / CGFloat(max(enemy.maxHP, 1))))
                    }
                }
                .frame(width: 64, height: 8)
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text(enemy.kind.name))
            .accessibilityValue(Text("\(max(enemy.hp, 0))/\(enemy.maxHP)"))
        }
        if waiting > 0 {
            Text(L("+%lld en approche", waiting)).font(.rounded(13, .semibold)).foregroundStyle(Palette.gold)
        }
    }

    /// Composition de la vague à venir, regroupée par type d'engin.
    @ViewBuilder
    private var forecast: some View {
        let spawns = session.level.wave(session.waveIndex).spawns
        let groups = EnemyKind.allCases.compactMap { kind -> (EnemyKind, Int, Int)? in
            let same = spawns.filter { $0.kind == kind }
            return same.isEmpty ? nil : (kind, same.count, same.filter { $0.armored }.count)
        }
        Text("Prochaine vague").font(.rounded(12, .semibold)).foregroundStyle(.white.opacity(0.75))
        ForEach(groups, id: \.0) { group in
            HStack(spacing: 6) {
                Image(systemName: DuoIntel.icon(group.0))
                    .font(.system(size: 13, weight: .bold)).foregroundStyle(Palette.coral).frame(width: 18)
                Text(group.0.name).font(.rounded(13, .semibold)).foregroundStyle(.white)
                Spacer(minLength: 4)
                if group.2 > 0 {
                    Label("\(group.2)", systemImage: "shield.fill")
                        .font(.rounded(12)).foregroundStyle(Palette.gold)
                        .accessibilityLabel(Text(L("Cuirassés : %lld", group.2)))
                }
                Text("×\(group.1)").font(.rounded(15)).monospacedDigit().foregroundStyle(.white)
            }
        }
    }

    static func icon(_ kind: EnemyKind) -> String {
        switch kind {
        case .catapult: return "circle.hexagongrid.fill"
        case .ballista: return "location.north.line.fill"
        case .ram: return "bolt.horizontal.fill"
        case .airship: return "airplane"
        case .sapper: return "flame.fill"
        case .colossus: return "bolt.shield.fill"
        }
    }
}
