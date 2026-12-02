import Foundation

/// Variantes drôles des textes du jeu. Chaque variante garde le mot-clé de l'original, pour que
/// le joueur comprenne toujours la situation d'un coup d'œil.
enum Quips {
    static func pick(_ variants: [String]) -> String {
        variants.randomElement() ?? ""
    }

    /// Choix stable : un même `seed` donne toujours la même variante (utile dans une vue SwiftUI
    /// qui se redessine souvent).
    static func pick(_ variants: [String], seed: Int) -> String {
        guard !variants.isEmpty else { return "" }
        return variants[abs(seed) % variants.count]
    }

    static var breach: String {
        pick([L("Brèche !"), L("Brèche ! Oups."), L("Brèche ! Qui a laissé ça ouvert ?")])
    }

    static var cannonDown: String {
        pick([L("Canon hors service"), L("Canon hors service (il boude)"), L("Canon hors service. Il fume.")])
    }

    static var waveCleared: String {
        pick([L("Vague repoussée +250"), L("Vague repoussée +250. Bon débarras !"), L("Vague repoussée +250. Et que ça saute !")])
    }

    static var crystalExposed: String {
        pick([L("Cristal exposé !"), L("Cristal exposé ! Il a froid."), L("Cristal exposé ! Fermez la porte !")])
    }
}
