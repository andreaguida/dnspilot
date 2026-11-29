import Foundation

/// Una riga del registro strutturato scritto dal motore (state/events.log):
/// data<TAB>codice<TAB>argomenti… — tradotta al momento di mostrarla.
struct LogEvent: Identifiable, Equatable {
    let id: Int
    let date: Date
    let code: String
    let args: [String]

    static func parse(_ text: String) -> [LogEvent] {
        var out: [LogEvent] = []
        for (i, line) in text.split(separator: "\n").enumerated() {
            let f = line.split(separator: "\t", omittingEmptySubsequences: false).map(String.init)
            guard f.count >= 2, let t = TimeInterval(f[0]) else { continue }
            out.append(LogEvent(id: i, date: Date(timeIntervalSince1970: t), code: f[1], args: Array(f.dropFirst(2))))
        }
        return out
    }

    private func arg(_ i: Int) -> String { i < args.count ? args[i] : "" }

    var isChange: Bool { code == "change" || code == "change_user" }
    var isAutomaticChange: Bool { code == "change" }
    var isError: Bool { code == "error_perm" }

    /// Testo nella lingua attiva dell'app.
    var message: String {
        switch code {
        case "check":
            return L("Controllo su \(arg(0)): in uso \(Self.label(arg(1))) (\(Self.ms(arg(2)))), consigliati \(Self.label(arg(3))) (\(Self.ms(arg(4))))",
                     "Check on \(arg(0)): in use \(Self.label(arg(1))) (\(Self.ms(arg(2)))), suggested \(Self.label(arg(3))) (\(Self.ms(arg(4))))")
        case "change":
            return L("Cambio su \(arg(0)): \(Self.label(arg(1))) → \(Self.label(arg(2))) (\(Self.reason(arg(3))))",
                     "Change on \(arg(0)): \(Self.label(arg(1))) → \(Self.label(arg(2))) (\(Self.reason(arg(3))))")
        case "change_user":
            return L("Cambio su \(arg(0)): \(Self.label(arg(1))) → \(Self.label(arg(2))) (scelto da te)",
                     "Change on \(arg(0)): \(Self.label(arg(1))) → \(Self.label(arg(2))) (your choice)")
        case "no_change":
            return L("Nessun cambio su \(arg(0)), restano \(Self.label(arg(1))) (\(Self.ms(arg(2)))): \(Self.reason(arg(3)))",
                     "No change on \(arg(0)), keeping \(Self.label(arg(1))) (\(Self.ms(arg(2)))): \(Self.reason(arg(3)))")
        case "no_answer":
            return L("Nessun DNS risponde su \(arg(0)): connessione assente o bloccata, nessuna modifica",
                     "No DNS server answers on \(arg(0)): no connection or blocked, nothing changed")
        case "new_network":
            return L("Nuova rete rilevata su \(arg(0)) (\(arg(1)))", "New network detected on \(arg(0)) (\(arg(1)))")
        case "error_perm":
            return L("Errore: macOS non ha permesso di impostare \(Self.label(arg(1))) su \(arg(0)) (serve un account amministratore)",
                     "Error: macOS did not allow setting \(Self.label(arg(1))) on \(arg(0)) (an administrator account is required)")
        case "reset":
            return L("Ripristinati i DNS automatici su \(arg(0))", "Automatic DNS restored on \(arg(0))")
        default:
            return ([code] + args).joined(separator: " ")
        }
    }

    /// Versione breve di un cambio, per la scheda Stato e le notifiche.
    var changeSummary: String {
        guard isChange else { return message }
        return L("Ora uso \(Self.label(arg(2)))", "Now using \(Self.label(arg(2)))")
    }

    var dateText: String {
        let f = DateFormatter()
        f.locale = Locale(identifier: AppLanguage.isItalian ? "it_IT" : "en_US")
        f.dateStyle = .short
        f.timeStyle = .medium
        return f.string(from: date)
    }

    static func label(_ raw: String) -> String {
        var s = raw.replacingOccurrences(of: "-", with: " ")
        if s.hasPrefix("@auto") {
            s = L("DNS della rete", "network DNS") + s.dropFirst(5)
        }
        return s
    }

    static func ms(_ raw: String) -> String {
        guard let n = Int(raw), n < 99999 else { return L("non risponde", "no answer") }
        return "\(n) ms"
    }

    static func reason(_ raw: String) -> String {
        let p = raw.split(separator: "|", omittingEmptySubsequences: false).map(String.init)
        func a(_ i: Int) -> String { i < p.count ? p[i].replacingOccurrences(of: "-", with: " ") : "" }
        switch p.first ?? "" {
        case "none_active": return L("non c'era nessun DNS attivo", "no DNS server was active")
        case "current_dead": return L("i DNS in uso non rispondono", "the current DNS servers do not answer")
        case "network_excluded": return L("hai scelto di non usare i DNS della rete", "you chose not to use the network DNS")
        case "already_fastest": return L("sono già i più veloci", "they are already the fastest")
        case "secondary_dead": return L("il DNS secondario \(a(1)) non risponde", "the secondary DNS \(a(1)) does not answer")
        case "faster": return L("\(a(1)) risponde in \(a(2)) ms contro \(a(3)) ms", "\(a(1)) answers in \(a(2)) ms vs \(a(3)) ms")
        case "below": return L("\(a(1)) è più veloce di soli \(a(2)) ms, sotto la soglia", "\(a(1)) is only \(a(2)) ms faster, below the threshold")
        case "fixed": return L("modalità DNS fissi", "fixed DNS mode")
        case "fixed_dead": return L("i DNS fissi non rispondono su questa rete", "the fixed DNS do not answer on this network")
        default: return raw
        }
    }
}
