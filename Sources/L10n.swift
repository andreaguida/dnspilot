import Foundation

/// Lingua dell'app: segue il sistema (italiano se macOS è in italiano, altrimenti inglese)
/// oppure quella scelta nelle impostazioni.
enum AppLanguage: String, CaseIterable, Identifiable {
    case system, it, en

    var id: String { rawValue }

    static let defaultsKey = "language"

    static var current: AppLanguage {
        AppLanguage(rawValue: UserDefaults.standard.string(forKey: defaultsKey) ?? "") ?? .system
    }

    /// true se i testi vanno mostrati in italiano.
    static var isItalian: Bool {
        switch current {
        case .it: return true
        case .en: return false
        case .system: return (Locale.preferredLanguages.first ?? "en").lowercased().hasPrefix("it")
        }
    }

    var title: String {
        switch self {
        case .system: return L("Come il sistema", "Same as system")
        case .it: return "Italiano"
        case .en: return "English"
        }
    }
}

/// Restituisce il testo nella lingua attiva: L("Italiano", "English").
func L(_ italian: String, _ english: String) -> String {
    AppLanguage.isItalian ? italian : english
}
