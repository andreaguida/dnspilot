import Foundation
import SwiftUI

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

    /// I testi di sistema (pulsanti Annulla/OK, menu standard) seguono AppleLanguages,
    /// che macOS legge solo all'avvio: si imposta qui e vale dal riavvio successivo.
    static func applyToSystemStrings(_ lang: AppLanguage) {
        let d = UserDefaults.standard
        switch lang {
        case .system: d.removeObject(forKey: "AppleLanguages")
        case .it: d.set(["it"], forKey: "AppleLanguages")
        case .en: d.set(["en"], forKey: "AppleLanguages")
        }
    }

    /// Lingua con cui è partita l'app (per sapere se serve un riavvio).
    static let atLaunch: Bool = isItalian

    var title: String {
        switch self {
        case .system: return L("Come il sistema", "Same as system")
        case .it: return "Italiano"
        case .en: return "English"
        }
    }
}

/// Contenitore di ogni finestra: quando cambia la lingua ricostruisce tutta la vista,
/// così si traducono anche le parti che SwiftUI non ridisegnerebbe da sola
/// (banner e righe senza dati propri).
struct LanguageRoot<Content: View>: View {
    @ObservedObject var store = Store.shared
    let content: Content

    init(@ViewBuilder content: () -> Content) { self.content = content() }

    var body: some View {
        content
            .id(store.language)
            .environmentObject(store)
    }
}

/// Restituisce il testo nella lingua attiva: L("Italiano", "English").
func L(_ italian: String, _ english: String) -> String {
    AppLanguage.isItalian ? italian : english
}
