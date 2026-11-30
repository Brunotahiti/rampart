import AVFoundation
import SwiftUI

/// Écran de démarrage. Si une vidéo `intro.mp4` est présente dans l'app, elle est jouée
/// (et peut être passée) ; sinon le logo animé s'affiche seul.
struct SplashView: View {
    @EnvironmentObject private var router: AppRouter
    @State private var appeared = false
    @State private var showVideo = Bundle.main.url(forResource: "intro", withExtension: "mp4") != nil
    @State private var left = false

    var body: some View {
        ZStack {
            SkyBackground()
            if showVideo, let url = Bundle.main.url(forResource: "intro", withExtension: "mp4") {
                IntroVideoPlayer(url: url) {
                    withAnimation(.easeInOut(duration: 0.5)) { showVideo = false }
                    scheduleExit(after: 1.6)
                }
                .ignoresSafeArea()
                .transition(.opacity)
                VStack {
                    Spacer()
                    HStack {
                        Spacer()
                        Button("Passer") { leave() }
                            .buttonStyle(BastionButtonStyle(kind: .quiet, height: 44))
                            .frame(width: 120)
                    }
                }
                .padding(20)
            } else {
                VStack(spacing: 22) {
                    LogoView(scale: 1.25)
                        .scaleEffect(appeared ? 1 : 0.8)
                        .opacity(appeared ? 1 : 0)
                    Text("Touche l’écran pour commencer")
                        .font(.rounded(16, .semibold))
                        .foregroundStyle(.white.opacity(0.75))
                        .opacity(appeared ? 1 : 0)
                }
            }
        }
        .contentShape(Rectangle())
        .onTapGesture {
            if !showVideo { leave() }
        }
        .onAppear {
            withAnimation(.spring(response: 0.7, dampingFraction: 0.7)) { appeared = true }
            if !showVideo { scheduleExit(after: 2.4) }
        }
    }

    private func scheduleExit(after delay: Double) {
        DispatchQueue.main.asyncAfter(deadline: .now() + delay) { leave() }
    }

    private func leave() {
        guard !left, router.screen == .splash else { return }
        left = true
        router.go(.menu)
    }
}

/// Lecture plein écran sans commandes, son coupé pour ne pas couvrir la musique du jeu.
struct IntroVideoPlayer: UIViewRepresentable {
    let url: URL
    let onFinish: () -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(onFinish: onFinish)
    }

    func makeUIView(context: Context) -> PlayerView {
        let view = PlayerView()
        let player = AVPlayer(url: url)
        player.isMuted = true
        view.playerLayer.player = player
        view.playerLayer.videoGravity = .resizeAspectFill
        context.coordinator.observe(player)
        player.play()
        return view
    }

    func updateUIView(_ uiView: PlayerView, context: Context) {}

    static func dismantleUIView(_ uiView: PlayerView, coordinator: Coordinator) {
        uiView.playerLayer.player?.pause()
        coordinator.stop()
    }

    final class PlayerView: UIView {
        override class var layerClass: AnyClass { AVPlayerLayer.self }
        var playerLayer: AVPlayerLayer { layer as! AVPlayerLayer }
    }

    final class Coordinator {
        private let onFinish: () -> Void
        private var token: NSObjectProtocol?

        init(onFinish: @escaping () -> Void) {
            self.onFinish = onFinish
        }

        func observe(_ player: AVPlayer) {
            token = NotificationCenter.default.addObserver(
                forName: .AVPlayerItemDidPlayToEndTime, object: player.currentItem, queue: .main
            ) { [weak self] _ in
                self?.onFinish()
            }
        }

        func stop() {
            if let token { NotificationCenter.default.removeObserver(token) }
            token = nil
        }
    }
}
