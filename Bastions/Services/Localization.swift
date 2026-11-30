import Foundation

/// Le français est la langue source : la clé de traduction est le texte français lui-même.
/// Les traductions anglaises sont dans `en.lproj/Localizable.strings`.
func L(_ key: String) -> String {
    NSLocalizedString(key, comment: "")
}

func L(_ key: String, _ arguments: CVarArg...) -> String {
    String(format: NSLocalizedString(key, comment: ""), arguments: arguments)
}
