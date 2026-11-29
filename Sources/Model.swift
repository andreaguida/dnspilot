import Foundation
import AppKit
import SwiftUI
import Network

// MARK: - Percorsi: tutto nella Libreria dell'utente, niente cartelle di sistema

enum Paths {
    static let support: String = {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        return base.appendingPathComponent("DNS Pilot").path
    }()
    static let conf = support + "/dnspilot.conf"
    static let resolvers = support + "/resolvers.conf"
    static let paused = support + "/paused"
    static let state = support + "/state"
    static let results = state + "/last_results"
    static let lastChange = state + "/last_change"
    static let lastRun = state + "/last_run"
    static let running = state + "/running"
    static let error = state + "/error"
    static let proposal = state + "/proposal"
    static let events = state + "/events.log"
    static let log = NSHomeDirectory() + "/Library/Logs/DNS Pilot.log"
    static let engineDir = (Bundle.main.resourceURL ?? URL(fileURLWithPath: "/")).appendingPathComponent("engine").path
    static let engine = engineDir + "/dnspilot"

    // Versione precedente con servizio di sistema: le impostazioni vengono importate
    static let legacyEtc = "/usr/local/etc/dnspilot"
    static let legacyDaemon = "/Library/LaunchDaemons/it.andreaguida.dnspilot.plist"
}

/// Il motore (script bash incluso nell'app) eseguito con i permessi dell'utente.
enum Engine {
    static var environment: [String: String] {
        var env = ProcessInfo.processInfo.environment
        env["DNSPILOT_ETC"] = Paths.support
        env["DNSPILOT_STATE"] = Paths.state
        env["DNSPILOT_LOG"] = Paths.log
        env["DNSPILOT_APP"] = "1"
        env["DNSPILOT_LANG"] = AppLanguage.isItalian ? "it" : "en"
        return env
    }

    @discardableResult
    static func run(_ args: [String]) -> String {
        Shell.run("/bin/bash", [Paths.engine] + args, environment: environment)
    }

    /// Crea la cartella delle impostazioni e copia i valori predefiniti al primo avvio.
    static func prepare() {
        let fm = FileManager.default
        try? fm.createDirectory(atPath: Paths.state, withIntermediateDirectories: true)
        for file in ["dnspilot.conf", "resolvers.conf"] {
            let target = Paths.support + "/" + file
            guard !fm.fileExists(atPath: target) else { continue }
            let legacy = Paths.legacyEtc + "/" + file
            let source = fm.isReadableFile(atPath: legacy) ? legacy : Paths.engineDir + "/" + file
            try? fm.copyItem(atPath: source, toPath: target)
        }
        // La vecchia modalità "DNS fissi" non esiste più: ora si sceglie a mano con conferma
        var conf = ConfigFile(text: readText(Paths.conf))
        if conf.get("MODE") == "fixed" {
            conf.set("MODE", "auto")
            try? conf.text.write(toFile: Paths.conf, atomically: false, encoding: .utf8)
        }
        run(["_save-original"])
    }

    static var legacyServiceInstalled: Bool {
        FileManager.default.fileExists(atPath: Paths.legacyDaemon)
    }
}

func readText(_ path: String) -> String {
    (try? String(contentsOfFile: path, encoding: .utf8)) ?? ""
}

enum Shell {
    static func run(_ path: String, _ args: [String] = [], environment: [String: String]? = nil) -> String {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: path)
        process.arguments = args
        if let environment = environment { process.environment = environment }
        let out = Pipe()
        process.standardOutput = out
        process.standardError = Pipe()
        do { try process.run() } catch { return "" }
        let data = out.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        return String(data: data, encoding: .utf8) ?? ""
    }
}

func isValidIP(_ s: String) -> Bool {
    if s.contains(":") {
        return s.range(of: "^[0-9A-Fa-f:]+$", options: .regularExpression) != nil
    }
    let parts = s.split(separator: ".", omittingEmptySubsequences: false)
    return parts.count == 4 && parts.allSatisfy { p -> Bool in
        guard let n = Int(p) else { return false }
        return (0...255).contains(n)
    }
}

// MARK: - dnspilot.conf

struct ConfigFile: Equatable {
    var lines: [String] = []

    init() {}
    init(text: String) { lines = text.components(separatedBy: "\n") }

    var text: String { lines.joined(separator: "\n") }

    func get(_ key: String) -> String? {
        for line in lines {
            let s = line.trimmingCharacters(in: .whitespaces)
            guard s.hasPrefix(key + "=") else { continue }
            var v = String(s.dropFirst(key.count + 1))
            if let hash = v.firstIndex(of: "#") { v = String(v[..<hash]) }
            v = v.trimmingCharacters(in: .whitespaces)
            if v.count >= 2, v.hasPrefix("\""), v.hasSuffix("\"") { v = String(v.dropFirst().dropLast()) }
            return v
        }
        return nil
    }

    mutating func set(_ key: String, _ value: String) {
        let newLine = "\(key)=\"\(value)\""
        if let i = lines.firstIndex(where: { $0.trimmingCharacters(in: .whitespaces).hasPrefix(key + "=") }) {
            lines[i] = newLine
        } else if lines.last == "" {
            lines.insert(newLine, at: lines.count - 1)
        } else {
            lines.append(newLine)
        }
    }
}

// MARK: - Filtri e server

enum Filter: String, CaseIterable, Identifiable, Hashable {
    case adblock, famiglia, sicurezza

    var id: String { rawValue }

    var label: String {
        switch self {
        case .adblock: return L("Pubblicità", "Ads")
        case .famiglia: return L("Adulti", "Adult")
        case .sicurezza: return "Malware"
        }
    }
    var longLabel: String {
        switch self {
        case .adblock: return L("Pubblicità e tracker", "Ads and trackers")
        case .famiglia: return L("Siti per adulti", "Adult websites")
        case .sicurezza: return L("Malware e phishing", "Malware and phishing")
        }
    }
    var toggleTitle: String {
        switch self {
        case .adblock: return L("Includi i DNS che bloccano pubblicità e tracker", "Include DNS servers that block ads and trackers")
        case .famiglia: return L("Includi i DNS che bloccano i siti per adulti", "Include DNS servers that block adult websites")
        case .sicurezza: return L("Includi i DNS che bloccano malware e phishing", "Include DNS servers that block malware and phishing")
        }
    }
    var toggleDetail: String {
        switch self {
        case .adblock: return L("Ad esempio AdGuard. Alcuni siti e app potrebbero non funzionare come previsto.", "For example AdGuard. Some websites and apps may not work as expected.")
        case .famiglia: return L("Ad esempio Cloudflare Family e OpenDNS FamilyShield.", "For example Cloudflare Family and OpenDNS FamilyShield.")
        case .sicurezza: return L("Ad esempio Quad9. Consigliato: non blocca nulla di legittimo.", "For example Quad9. Recommended: it blocks nothing legitimate.")
        }
    }
    var symbol: String {
        switch self {
        case .adblock: return "hand.raised.fill"
        case .famiglia: return "figure.and.child.holdinghands"
        case .sicurezza: return "shield.lefthalf.filled"
        }
    }
    var color: Color {
        switch self {
        case .adblock: return .orange
        case .famiglia: return .pink
        case .sicurezza: return .blue
        }
    }
    var confKey: String {
        switch self {
        case .adblock: return "INCLUDE_ADBLOCK"
        case .famiglia: return "INCLUDE_FAMILY"
        case .sicurezza: return "INCLUDE_SECURITY"
        }
    }
    var defaultOn: Bool { self == .sicurezza }
}

struct Resolver: Identifiable, Equatable {
    var id: String { name }
    var name: String
    var ips: [String]
    var tags: [String]
    var enabled: Bool

    var line: String {
        let fields = [name] + ips + tags.map { "@" + $0 }
        return (enabled ? "" : "#off ") + fields.joined(separator: "  ")
    }
}

enum ResolversFile {
    static let header = """
    # DNS Pilot — server da confrontare (gestito anche dall'app)
    # Formato: Nome IP1 [IP2 ...] [@adblock] [@famiglia] [@sicurezza]
    # Le righe che iniziano con "#off " sono server disattivati.

    """

    static func parse(_ text: String) -> [Resolver] {
        var out: [Resolver] = []
        var seen = Set<String>()
        for raw in text.components(separatedBy: .newlines) {
            var line = raw.trimmingCharacters(in: .whitespaces)
            var enabled = true
            if line.hasPrefix("#off ") {
                enabled = false
                line = String(line.dropFirst(5))
            } else if line.isEmpty || line.hasPrefix("#") {
                continue
            }
            if let hash = line.firstIndex(of: "#") { line = String(line[..<hash]) }
            let tokens = line.split(whereSeparator: { $0 == " " || $0 == "\t" }).map(String.init)
            guard tokens.count >= 2, !seen.contains(tokens[0]) else { continue }
            seen.insert(tokens[0])
            let rest = tokens.dropFirst()
            out.append(Resolver(name: tokens[0],
                                ips: rest.filter { !$0.hasPrefix("@") },
                                tags: rest.filter { $0.hasPrefix("@") }.map { String($0.dropFirst()) },
                                enabled: enabled))
        }
        return out
    }

    static func render(_ list: [Resolver]) -> String {
        header + list.map(\.line).joined(separator: "\n") + "\n"
    }
}

// MARK: - Risultati delle misure

struct ResultRow: Identifiable, Equatable {
    var id: String { ip }
    let score: Int?        // nil = non risponde
    let name: String
    let ip: String
    let fails: Int
    let total: Int

    var displayName: String {
        switch name {
        case "Rete": return L("Router / operatore", "Router / provider")
        case "Manuale": return L("Impostato a mano", "Set manually")
        case "Fisso": return L("DNS fisso", "Fixed DNS")
        default: return name.replacingOccurrences(of: "-", with: " ")
        }
    }

    static func parse(_ text: String) -> [ResultRow] {
        text.split(separator: "\n").compactMap { line -> ResultRow? in
            let f = line.split(separator: " ").map(String.init)
            guard f.count >= 5, let s = Int(f[0]) else { return nil }
            return ResultRow(score: s >= 99999 ? nil : s, name: f[1], ip: f[2],
                             fails: Int(f[3]) ?? 0, total: Int(f[4]) ?? 0)
        }
    }
}

struct Provider: Identifiable, Equatable {
    var id: String { name }
    let name: String
    let best: Int?
    let usableIPs: [String]
    let allIPs: [String]

    var displayName: String { name.replacingOccurrences(of: "-", with: " ") }
}

// MARK: - Proposta del controllo manuale

struct Proposal: Equatable {
    var values: [String: String]

    init?(text: String) {
        var v: [String: String] = [:]
        for line in text.split(separator: "\n") {
            let kv = line.split(separator: "=", maxSplits: 1, omittingEmptySubsequences: false)
            if kv.count == 2 { v[String(kv[0])] = String(kv[1]) }
        }
        guard !v.isEmpty else { return nil }
        values = v
    }

    var offline: Bool { values["error"] == "offline" }
    var target: [String] { (values["target"] ?? "").split(separator: " ").map(String.init) }
    var targetLabel: String {
        target == ["auto"] ? L("i DNS della rete", "the network DNS") : Proposal.pretty(values["target_label"] ?? "")
    }
    var currentLabel: String {
        let l = values["current_label"] ?? ""
        let automatic = l.hasPrefix("automatici della rete") || l.hasPrefix("automatic network DNS")
        return automatic ? L("DNS della rete", "network DNS") : Proposal.pretty(l)
    }
    var currentMs: Int? { Proposal.ms(values["current_ms"]) }
    var bestMs: Int? { Proposal.ms(values["best_ms"]) }
    var worth: Bool { values["worth"] == "yes" }
    var same: Bool { values["same"] == "yes" }
    var currentDead: Bool { !offline && currentMs == nil }
    var actionable: Bool { !offline && !same && !target.isEmpty }
    var gain: Int? {
        guard let c = currentMs, let b = bestMs else { return nil }
        return c - b
    }

    static func ms(_ s: String?) -> Int? {
        guard let s = s, let n = Int(s), n < 99999 else { return nil }
        return n
    }
    static func pretty(_ s: String) -> String { s.replacingOccurrences(of: "-", with: " ") }
}

// MARK: - Fotografia dello stato, letta in background

struct Snapshot: Equatable {
    var info: [String: String] = [:]
    var permissionError = false
    var resultsText = ""
    var lastChange = ""
    var eventsText = ""
    var lastRun: Date?
    var measuring = false
    var configText = ""
    var resolversText = ""
    var proposalText = ""
    var relayActive: Bool?

    static func load() -> Snapshot {
        var s = Snapshot()
        let fm = FileManager.default
        for line in Engine.run(["info"]).split(separator: "\n") {
            let kv = line.split(separator: "=", maxSplits: 1, omittingEmptySubsequences: false)
            if kv.count == 2 { s.info[String(kv[0])] = String(kv[1]).trimmingCharacters(in: .whitespaces) }
        }
        s.permissionError = fm.fileExists(atPath: Paths.error)
        s.resultsText = readText(Paths.results)
        s.lastChange = readText(Paths.lastChange).trimmingCharacters(in: .whitespacesAndNewlines)
        s.eventsText = readText(Paths.events)
        if let t = TimeInterval(readText(Paths.lastRun).trimmingCharacters(in: .whitespacesAndNewlines)) {
            s.lastRun = Date(timeIntervalSince1970: t)
        }
        s.measuring = fm.fileExists(atPath: Paths.running)
        s.configText = readText(Paths.conf)
        s.resolversText = readText(Paths.resolvers)
        s.proposalText = readText(Paths.proposal)
        s.relayActive = PrivateRelay.isActive()
        return s
    }
}

// MARK: - Store

@MainActor
final class Store: ObservableObject {
    static let shared = Store()

    @Published var snap = Snapshot()
    @Published var config = ConfigFile()
    @Published var resolvers: [Resolver] = []
    @Published var results: [ResultRow] = []
    @Published var errorMessage: String?
    @Published var events: [LogEvent] = []

    /// Ultimo cambio di DNS, nella lingua attiva.
    var lastChangeText: String? {
        guard let e = events.last(where: { $0.isChange }) else { return nil }
        return Store.relative(e.date).capitalizedFirst + ": " + e.changeSummary
    }
    /// Cambiando lingua tutte le viste che osservano lo store si ridisegnano.
    @Published var language: AppLanguage = AppLanguage.current

    func setLanguage(_ lang: AppLanguage) {
        UserDefaults.standard.set(lang.rawValue, forKey: AppLanguage.defaultsKey)
        AppLanguage.applyToSystemStrings(lang)
        language = lang
        SettingsWindow.relabel()
    }

    @Published private(set) var engineBusy = false
    @Published private(set) var checking = false

    private var refreshTimer: Timer?
    private var engineTimer: Timer?
    private var started = false
    private var seenChange: String?
    private var pendingForce = false
    private var networkTask: Task<Void, Never>?
    private let pathMonitor = NWPathMonitor()

    func start() {
        guard !started else { return }
        started = true
        Engine.prepare()
        refresh()
        runEngine(force: false)
        refreshTimer = Timer.scheduledTimer(withTimeInterval: 4, repeats: true) { _ in
            Task { @MainActor in Store.shared.refresh() }
        }
        // Il motore decide da solo se è ora di misurare (intervallo scelto o rete cambiata)
        engineTimer = Timer.scheduledTimer(withTimeInterval: 300, repeats: true) { _ in
            Task { @MainActor in Store.shared.runEngine(force: false) }
        }
        pathMonitor.pathUpdateHandler = { _ in
            Task { @MainActor in Store.shared.networkChanged() }
        }
        pathMonitor.start(queue: DispatchQueue(label: "it.andreaguida.dnspilot.network"))
        // Al risveglio dallo stop si ricontrolla subito
        NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.didWakeNotification, object: nil, queue: .main) { _ in
            Task { @MainActor in Store.shared.networkChanged() }
        }
    }

    func runEngine(force: Bool) {
        if engineBusy {
            if force { pendingForce = true }
            return
        }
        engineBusy = true
        if force { snap.measuring = true }
        Task.detached(priority: .utility) {
            Engine.run(force ? ["run", "--force"] : ["run"])
            await Store.shared.engineFinished()
        }
    }

    private func engineFinished() {
        engineBusy = false
        refresh()
        if pendingForce {
            pendingForce = false
            runEngine(force: true)
        }
    }

    private func networkChanged() {
        networkTask?.cancel()
        networkTask = Task { @MainActor in
            try? await Task.sleep(nanoseconds: 4_000_000_000)
            guard !Task.isCancelled else { return }
            Store.shared.runEngine(force: false)
            Store.shared.refresh()
        }
    }

    // MARK: Controllo manuale e applicazione su conferma

    /// Misura tutti i server e prepara una proposta, senza cambiare nulla.
    func checkNow(confirm: Bool = true) {
        guard !checking else { return }
        checking = true
        Task.detached(priority: .userInitiated) {
            Engine.run(["check"])
            let s = Snapshot.load()
            await Store.shared.checkFinished(s, confirm: confirm)
        }
    }

    private func checkFinished(_ s: Snapshot, confirm: Bool) {
        checking = false
        apply(s)
        if confirm { ProposalAlert.present() }
    }

    /// Applica i DNS scelti o confermati dall'utente ("auto" = DNS della rete).
    func applyDNS(_ target: [String]) {
        guard !target.isEmpty else { return }
        Task.detached(priority: .userInitiated) {
            Engine.run(["apply"] + target)
            let s = Snapshot.load()
            await Store.shared.applied(s)
        }
    }

    private func applied(_ s: Snapshot) {
        // il cambio l'ha deciso l'utente: niente notifica (non è "change" automatico)
        apply(s)
    }

    func applyProposal() {
        if let p = proposal, p.actionable { applyDNS(p.target) }
    }

    func useProvider(_ p: Provider) {
        let ips = p.usableIPs.isEmpty ? p.allIPs : p.usableIPs
        // una scelta fatta a mano non deve essere scavalcata dalla ricerca automatica
        if autoSwitch { setConf("AUTO_SWITCH", "no") }
        applyDNS(Array(ips.prefix(2)))
    }

    @discardableResult
    func applyManual(_ text: String) -> Bool {
        let ips = text.split(whereSeparator: { $0 == " " || $0 == "," }).map(String.init)
        guard !ips.isEmpty, ips.allSatisfy(isValidIP) else {
            errorMessage = L("Scrivi uno o più indirizzi IP separati da uno spazio.", "Enter one or more IP addresses separated by a space.")
            return false
        }
        errorMessage = nil
        if autoSwitch { setConf("AUTO_SWITCH", "no") }
        applyDNS(ips)
        return true
    }

    func resetToNetworkDNS() {
        if autoSwitch { setConf("AUTO_SWITCH", "no") }
        applyDNS(["auto"])
    }

    func setAutoSwitch(_ on: Bool) {
        setConf("MODE", "auto")
        setConf("AUTO_SWITCH", on ? "yes" : "no")
        if on { runEngine(force: true) }
    }

    /// Dopo un cambio di filtri o server: in automatico si rimisura subito, in manuale si aspetta l'utente.
    private func settingsChanged() {
        if autoSwitch { runEngine(force: true) }
    }

    func refresh() {
        Task.detached(priority: .utility) {
            let s = Snapshot.load()
            await Store.shared.apply(s)
        }
    }

    private func apply(_ s: Snapshot) {
        if s.configText != snap.configText { config = ConfigFile(text: s.configText) }
        if s.resolversText != snap.resolversText { resolvers = ResolversFile.parse(s.resolversText) }
        if s.resultsText != snap.resultsText { results = ResultRow.parse(s.resultsText) }
        if s.eventsText != snap.eventsText { events = LogEvent.parse(s.eventsText) }
        // Notifica solo per i cambi fatti dalla ricerca automatica, non per quelli scelti dall'utente
        let last = events.last(where: { $0.isChange })
        let key = last.map { "\($0.date.timeIntervalSince1970)\($0.code)" }
        if let seen = seenChange, let last = last, key != seen, last.isAutomaticChange, notifyEnabled {
            Notifier.post(last.changeSummary)
        }
        seenChange = key ?? ""
        if s != snap { snap = s }
    }

    // MARK: Stato derivato

    var info: [String: String] { snap.info }
    var measuring: Bool { snap.measuring || engineBusy || checking }
    var permissionError: Bool { snap.permissionError }
    var relayActive: Bool { snap.relayActive == true }
    var autoSwitch: Bool { confFlag("AUTO_SWITCH", default: false) }
    var proposal: Proposal? { Proposal(text: snap.proposalText) }
    var service: String { info["service"] ?? "" }
    var notifyEnabled: Bool { confFlag("NOTIFY", default: true) }

    var usingNetworkDNS: Bool { (info["dns"] ?? "").isEmpty }

    var currentDNS: [String] {
        let manual = (info["dns"] ?? "").split(separator: " ").map(String.init)
        if !manual.isEmpty { return manual }
        return (info["network_dns"] ?? "").split(separator: " ").map(String.init)
    }

    func row(for ip: String) -> ResultRow? { results.first { $0.ip == ip } }

    /// Un indirizzo che non risponde mentre un altro dello stesso provider sì:
    /// non è il provider a essere giù, è la rete che lo blocca (es. 1.1.1.1 su alcuni operatori).
    func blockedByNetwork(_ r: ResultRow) -> Bool {
        guard r.score == nil, !["Rete", "Manuale", "Fisso"].contains(r.name) else { return false }
        return results.contains { $0.name == r.name && $0.ip != r.ip && $0.score != nil }
    }

    func name(for ip: String) -> String {
        if let r = row(for: ip), !["Rete", "Manuale", "Fisso"].contains(r.name) { return r.displayName }
        if let r = resolvers.first(where: { $0.ips.contains(ip) }) { return r.name.replacingOccurrences(of: "-", with: " ") }
        return ""
    }

    var providers: [Provider] {
        var order: [String] = []
        var rows: [String: [ResultRow]] = [:]
        for r in results where !["Rete", "Manuale", "Fisso"].contains(r.name) {
            if rows[r.name] == nil { order.append(r.name) }
            rows[r.name, default: []].append(r)
        }
        return order.map { n -> Provider in
            let list = rows[n] ?? []
            let usable = list.filter { $0.score != nil }.sorted { ($0.score ?? 0) < ($1.score ?? 0) }
            return Provider(name: n, best: usable.first?.score, usableIPs: usable.map(\.ip), allIPs: list.map(\.ip))
        }
        .sorted { ($0.best ?? Int.max) < ($1.best ?? Int.max) }
    }

    var activeProviderName: String? {
        guard !usingNetworkDNS, let first = currentDNS.first else { return nil }
        if let r = row(for: first), !["Rete", "Manuale", "Fisso"].contains(r.name) { return r.name }
        return resolvers.first { $0.ips.contains(first) }?.name
    }

    var headline: String {
        if service.isEmpty { return L("Nessuna connessione", "No connection") }
        guard let ip = currentDNS.first else { return service }
        let who = usingNetworkDNS ? L("DNS della rete", "Network DNS") : name(for: ip)
        let ms = row(for: ip)?.score.map { " · \($0) ms" } ?? ""
        return (who.isEmpty ? ip : "\(who) \(ip)") + ms
    }

    var subline: String {
        var parts = [service.isEmpty ? "Offline" : service]
        parts.append(autoSwitch ? L("Automatico", "Automatic") : L("Manuale", "Manual"))
        if measuring {
            parts.append(L("controllo in corso…", "checking…"))
        } else if let d = snap.lastRun {
            parts.append(L("ultimo controllo ", "last checked ") + Store.relative(d))
        }
        return parts.joined(separator: " · ")
    }

    /// Simbolo da mostrare al posto del mappamondo, oppure nil per il mappamondo.
    var menuSymbol: String? {
        if service.isEmpty { return "wifi.slash" }
        if measuring { return "arrow.triangle.2.circlepath" }
        return nil
    }

    var maxScore: Int { max(results.compactMap(\.score).prefix(14).max() ?? 1, 1) }

    static func relative(_ d: Date) -> String {
        let f = RelativeDateTimeFormatter()
        f.locale = Locale(identifier: AppLanguage.isItalian ? "it_IT" : "en_US")
        f.unitsStyle = .full
        return f.localizedString(for: d, relativeTo: Date())
    }

    static func changeMessage(_ s: String) -> String {
        var body = s
        if let r = s.range(of: "  ") { body = String(s[r.upperBound...]) }
        if let arrow = body.range(of: " -> ") { body = L("Ora uso ", "Now using ") + body[arrow.upperBound...] }
        return body
    }

    static func legacyLogTail() -> String {
        readText(Paths.log).split(separator: "\n", omittingEmptySubsequences: false).suffix(400).joined(separator: "\n")
    }

    // MARK: Impostazioni

    func confFlag(_ key: String, default d: Bool) -> Bool {
        (config.get(key) ?? (d ? "yes" : "no")) == "yes"
    }

    func confIntValue(_ key: String, _ d: Int) -> Int { Int(config.get(key) ?? "") ?? d }

    func confBool(_ key: String, default d: Bool, apply: Bool = false) -> Binding<Bool> {
        Binding(get: { self.confFlag(key, default: d) },
                set: { self.setConf(key, $0 ? "yes" : "no", apply: apply) })
    }

    func confInt(_ key: String, default d: Int) -> Binding<Int> {
        Binding(get: { self.confIntValue(key, d) },
                set: { self.setConf(key, String($0)) })
    }

    func setConf(_ key: String, _ value: String, apply: Bool = false) {
        config.set(key, value)
        guard write(config.text, to: Paths.conf) else { return }
        snap.configText = config.text
        if apply { settingsChanged() }
    }

    func isExcludedByFilters(_ r: Resolver) -> Bool {
        r.tags.contains { t -> Bool in
            guard let f = Filter(rawValue: t) else { return false }
            return !confFlag(f.confKey, default: f.defaultOn)
        }
    }

    func bestScore(for r: Resolver) -> Int? {
        results.filter { r.ips.contains($0.ip) }.compactMap(\.score).min()
    }

    func setResolver(_ name: String, enabled: Bool) {
        var list = resolvers
        guard let i = list.firstIndex(where: { $0.name == name }) else { return }
        list[i].enabled = enabled
        saveResolvers(list)
    }

    func removeResolver(_ name: String) {
        saveResolvers(resolvers.filter { $0.name != name })
    }

    /// Restituisce un messaggio d'errore, oppure nil se il server è stato aggiunto.
    func addResolver(_ r: Resolver) -> String? {
        guard r.name.range(of: "^[A-Za-z0-9._-]+$", options: .regularExpression) != nil else {
            return L("Il nome può contenere solo lettere, numeri, punti e trattini.", "The name can only contain letters, numbers, dots and dashes.")
        }
        guard !["Rete", "Manuale", "Fisso"].contains(r.name) else { return L("Questo nome è riservato.", "This name is reserved.") }
        guard !resolvers.contains(where: { $0.name.lowercased() == r.name.lowercased() }) else {
            return L("Esiste già un server con questo nome.", "A server with this name already exists.")
        }
        guard !r.ips.isEmpty, r.ips.allSatisfy(isValidIP) else { return L("Controlla gli indirizzi IP.", "Check the IP addresses.") }
        saveResolvers(resolvers + [r])
        return nil
    }

    private func saveResolvers(_ list: [Resolver]) {
        let text = ResolversFile.render(list)
        guard write(text, to: Paths.resolvers) else { return }
        resolvers = list
        snap.resolversText = text
        settingsChanged()
    }

    @discardableResult
    private func write(_ text: String, to path: String) -> Bool {
        do {
            try text.write(toFile: path, atomically: false, encoding: .utf8)
            errorMessage = nil
            return true
        } catch {
            errorMessage = L("Non riesco a salvare le impostazioni in ", "Can't save settings to ") + Paths.support
            return false
        }
    }
}

extension String {
    var capitalizedFirst: String { prefix(1).uppercased() + dropFirst() }
}
