import SwiftUI
import UIKit

/// État de la charnière des iPhone pliables. Quand l'appareil est ouvert et tenu à la verticale,
/// le jeu passe en « mode Duo » : le plateau sur l'écran du haut, le poste de commande en bas.
final class HingeMonitor: ObservableObject {
    static let shared = HingeMonitor()

    @Published var isOpen = false

    private init() {
        #if DEBUG
        // `-debugDuo` simule un appareil ouvert (voir aussi `DuoDebugFrame`).
        if ProcessInfo.processInfo.arguments.contains("-debugDuo") { isOpen = true }
        #endif
    }

    #if DEBUG
    static var isForced: Bool { ProcessInfo.processInfo.arguments.contains("-debugDuo") }
    #endif

    fileprivate func update(open: Bool) {
        #if DEBUG
        if HingeMonitor.isForced { return }
        #endif
        if open != isOpen { isOpen = open }
    }
}

/// Vue invisible qui écoute la charnière. Sans effet sur les appareils qui n'en ont pas.
struct HingeWatcher: UIViewRepresentable {
    func makeUIView(context: Context) -> UIView {
        let view = UIView()
        view.isUserInteractionEnabled = false
        if #available(iOS 27.1, *) {
            let interaction = UIHingeInteraction { _, update in
                let status = update.hinge?.status
                HingeMonitor.shared.update(open: status == .fullyOpen || status == .partiallyOpen)
            }
            view.addInteraction(interaction)
        }
        return view
    }

    func updateUIView(_ uiView: UIView, context: Context) {}
}

#if DEBUG
/// `-debugDuo` : affiche l'app dans un cadre aux dimensions de l'écran intérieur de l'iPhone Duo
/// (669 × 951 pt), avec un trait à l'emplacement de la pliure. À lancer sur un iPad en portrait.
struct DuoDebugFrame: ViewModifier {
    func body(content: Content) -> some View {
        if HingeMonitor.isForced {
            ZStack {
                Color.black.ignoresSafeArea()
                content
                    .frame(width: 669, height: 951)
                    .clipped()
                    .overlay(Rectangle().fill(Color.red.opacity(0.7)).frame(height: 1))
            }
        } else {
            content
        }
    }
}
#endif
