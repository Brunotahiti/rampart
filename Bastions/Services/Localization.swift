import Foundation

/// Le français est la langue source : la clé de traduction est le texte français lui-même.
/// Les traductions anglaises sont dans `en.lproj/Localizable.strings`.
/// L'anglais est la langue par défaut : tout appareil qui n'est pas en français l'affiche.
///
/// Choix de langue fait dans les réglages du jeu. Il passe par la préférence système
/// `AppleLanguages` de l'app : tout suit (textes, noms de niveaux, fenêtres d'autorisation),
/// mais seulement au lancement suivant.
enum GameLanguage {
    private static let key = "bastions.language"

    /// "" : langue de l'appareil ; sinon "en" ou "fr".
    static var current: String { UserDefaults.standard.string(forKey: key) ?? "" }

    static func set(_ code: String) {
        UserDefaults.standard.set(code, forKey: key)
        if code.isEmpty {
            UserDefaults.standard.removeObject(forKey: "AppleLanguages")
        } else {
            UserDefaults.standard.set([code], forKey: "AppleLanguages")
        }
    }
}

func L(_ key: String) -> String {
    NSLocalizedString(key, comment: "")
}

func L(_ key: String, _ arguments: CVarArg...) -> String {
    String(format: NSLocalizedString(key, comment: ""), arguments: arguments)
}
