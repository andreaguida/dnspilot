import Foundation
import AppKit

/// Relay privato di iCloud: quando è attivo le richieste DNS passano dal Relay
/// e i DNS impostati da DNS Pilot non vengono usati.
enum PrivateRelay {
    /// true = attivo, false = spento, nil = stato non leggibile (in quel caso non si avvisa).
    static func isActive() -> Bool? {
        guard let data = CFPreferencesCopyAppValue("NSPServiceStatusManagerInfo" as CFString,
                                                   "com.apple.networkserviceproxy" as CFString) as? Data,
              let archive = try? PropertyListSerialization.propertyList(from: data, options: [], format: nil) as? [String: Any],
              let objects = archive["$objects"] as? [Any] else { return nil }
        // L'oggetto con lo stato generale ha anche i dettagli per rete;
        // le voci della cronologia hanno invece una data di inizio e vanno ignorate.
        for case let object as [String: Any] in objects
            where object["PrivacyProxyNetworkStatuses"] != nil && object["PrivacyProxyServiceStatusStartDate"] == nil {
            if let status = object["PrivacyProxyServiceStatus"] as? Int { return status == 1 }
        }
        return nil
    }

    /// Apre le impostazioni di iCloud, dove si trova l'interruttore del Relay privato.
    /// Apple non consente alle app di spegnerlo direttamente.
    static func openSettings() {
        let candidates = [
            "x-apple.systempreferences:com.apple.preferences.AppleIDPrefPane?iCloud",
            "x-apple.systempreferences:"
        ]
        for string in candidates {
            if let url = URL(string: string), NSWorkspace.shared.open(url) { return }
        }
    }

    static var title: String {
        L("Il Relay privato di iCloud è attivo", "iCloud Private Relay is on")
    }

    static var detail: String {
        L("Con il Relay attivo le richieste DNS passano dai server di Apple, quindi i DNS scelti qui non vengono usati. Per disattivarlo, nelle impostazioni di iCloud apri \"Relay privato\" e spegnilo.",
          "While Private Relay is on, DNS requests go through Apple's servers, so the DNS chosen here aren't used. To turn it off, open \"Private Relay\" in your iCloud settings and switch it off.")
    }

    static var buttonTitle: String {
        L("Disattiva Relay privato…", "Turn off Private Relay…")
    }
}
