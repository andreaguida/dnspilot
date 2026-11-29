import SwiftUI
import AppKit

enum SettingsTab: Int, CaseIterable {
    case status, servers, settings, log, about

    var title: String {
        switch self {
        case .status: return L("Stato", "Status")
        case .servers: return "Server"
        case .settings: return L("Impostazioni", "Settings")
        case .log: return L("Registro", "Log")
        case .about: return "Info"
        }
    }

    var symbol: String {
        switch self {
        case .status: return "gauge.with.dots.needle.67percent"
        case .servers: return "server.rack"
        case .settings: return "gearshape"
        case .log: return "list.bullet.rectangle"
        case .about: return "info.circle"
        }
    }
}

// MARK: - Finestra principale con le schede nella toolbar, come le preferenze classiche di macOS

@MainActor
enum SettingsWindow {
    private static var controller: NSWindowController?

    static var window: NSWindow? { controller?.window }

    static func show(_ tab: SettingsTab? = nil) {
        if controller == nil { controller = makeController() }
        guard let controller = controller,
              let tabs = controller.contentViewController as? NSTabViewController else { return }
        if let tab = tab { tabs.selectedTabViewItemIndex = tab.rawValue }
        DockPolicy.windowWillShow()
        controller.showWindow(nil)
        controller.window?.makeKeyAndOrderFront(nil)
    }

    /// Aggiorna i nomi delle schede dopo un cambio di lingua.
    static func relabel() {
        guard let tabs = controller?.contentViewController as? NSTabViewController else { return }
        for (i, item) in tabs.tabViewItems.enumerated() {
            guard let tab = SettingsTab(rawValue: i) else { continue }
            item.label = tab.title
            item.viewController?.title = tab.title
        }
        if let selected = SettingsTab(rawValue: tabs.selectedTabViewItemIndex) {
            controller?.window?.title = selected.title
        }
    }

    private static func makeController() -> NSWindowController {
        let tabs = NSTabViewController()
        tabs.tabStyle = .toolbar
        add(to: tabs, .status, StatusPane())
        add(to: tabs, .servers, ServersPane())
        add(to: tabs, .settings, PreferencesPane())
        add(to: tabs, .log, LogPane())
        add(to: tabs, .about, AboutPane())

        let window = NSWindow(contentViewController: tabs)
        window.styleMask = [.titled, .closable, .miniaturizable]
        window.toolbarStyle = .preference
        window.isReleasedWhenClosed = false
        window.center()
        DockPolicy.track(window)
        return NSWindowController(window: window)
    }

    private static func add<V: View>(to tabs: NSTabViewController, _ tab: SettingsTab, _ view: V) {
        let host = NSHostingController(rootView: view.environmentObject(Store.shared))
        host.sizingOptions = [.preferredContentSize]
        host.title = tab.title
        let item = NSTabViewItem(viewController: host)
        item.label = tab.title
        item.image = NSImage(systemSymbolName: tab.symbol, accessibilityDescription: tab.title)
        tabs.addTabViewItem(item)
    }
}

struct Caption: View {
    let text: String
    init(_ text: String) { self.text = text }
    var body: some View {
        Text(text).font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
    }
}

// MARK: - Stato

struct StatusPane: View {
    @EnvironmentObject var store: Store

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 14) {
                Image(nsImage: NSApp.applicationIconImage)
                    .resizable()
                    .frame(width: 64, height: 64)
                VStack(alignment: .leading, spacing: 3) {
                    Text(store.headline).font(.title3.weight(.semibold))
                    Text(store.subline).foregroundStyle(.secondary)
                    if let change = store.lastChangeText {
                        Text(L("Ultimo cambio: ", "Last change: ") + change)
                            .font(.caption).foregroundStyle(.secondary).lineLimit(2)
                    }
                }
                Spacer()
            }

            if Engine.legacyServiceInstalled { LegacyBanner() }

            if store.relayActive { RelayBanner() }

            if store.permissionError {
                Notice(symbol: "lock.fill", color: .orange,
                       title: L("macOS non ha permesso di cambiare i DNS", "macOS did not allow changing the DNS"),
                       detail: L("Succede con gli account standard: DNS Pilot funziona sugli account amministratore. Le misure continuano a essere aggiornate.",
                                 "This happens with standard accounts: DNS Pilot works on administrator accounts. Measurements keep being updated."))
            }

            if let error = store.errorMessage {
                Label(error, systemImage: "exclamationmark.circle.fill").foregroundStyle(.red).font(.callout)
            }

            if let p = store.proposal, p.actionable { ProposalCard(proposal: p) }

            GroupBox {
                if store.results.isEmpty {
                    Text(store.measuring
                         ? L("Controllo in corso…", "Checking…")
                         : L("Premi \"Controlla i DNS\" per misurare i server sulla tua rete.",
                             "Click \"Check DNS\" to measure the servers on your network."))
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, minHeight: 140)
                } else {
                    VStack(spacing: 7) {
                        ForEach(store.results.prefix(14)) { r in
                            ResultLine(row: r, active: store.currentDNS.contains(r.ip), maxScore: store.maxScore,
                                       blocked: store.blockedByNetwork(r))
                        }
                    }
                    .padding(6)
                }
            } label: {
                Text(L("Classifica dell'ultimo controllo", "Latest check ranking")).font(.headline)
            }

            HStack {
                Toggle(L("Ricerca e cambio automatici", "Automatic search and switch"),
                       isOn: Binding(get: { store.autoSwitch }, set: { store.setAutoSwitch($0) }))
                Spacer()
                if store.measuring { ProgressView().controlSize(.small) }
                Button(L("Controlla i DNS", "Check DNS")) { store.checkNow() }
                    .buttonStyle(.borderedProminent)
                    .disabled(store.measuring)
            }
        }
        .padding(20)
        .frame(width: 660)
    }
}

struct ProposalCard: View {
    @EnvironmentObject var store: Store
    let proposal: Proposal

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: proposal.currentDead ? "exclamationmark.triangle.fill" : "bolt.fill")
                .font(.title2)
                .foregroundStyle(proposal.currentDead ? Color.orange : Color.blue)
            VStack(alignment: .leading, spacing: 2) {
                Text(L("Consigliati: ", "Suggested: ") + proposal.targetLabel).fontWeight(.semibold)
                Caption(detail)
            }
            Spacer()
            Button(L("Usa questi DNS", "Use these DNS")) { store.applyProposal() }
                .buttonStyle(.borderedProminent)
        }
        .padding(12)
        .background(Color.blue.opacity(0.08), in: RoundedRectangle(cornerRadius: 8))
    }

    private var detail: String {
        if proposal.currentDead { return L("I DNS in uso non rispondono.", "Your current DNS servers don't answer.") }
        let best = proposal.bestMs.map { "\($0) ms" } ?? "?"
        let current = proposal.currentMs.map { "\($0) ms" } ?? "?"
        let note = proposal.worth ? "" : L(" La differenza è minima.", " The difference is minimal.")
        return L("Rispondono in \(best) contro \(current) di quelli in uso.", "They answer in \(best) vs \(current) for your current ones.") + note
    }
}

struct Notice: View {
    let symbol: String
    let color: Color
    let title: String
    let detail: String

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: symbol).font(.title2).foregroundStyle(color)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).fontWeight(.semibold)
                Caption(detail)
            }
            Spacer()
        }
        .padding(12)
        .background(color.opacity(0.1), in: RoundedRectangle(cornerRadius: 8))
    }
}

struct RelayBanner: View {
    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "icloud.fill").font(.title2).foregroundStyle(.orange)
            VStack(alignment: .leading, spacing: 2) {
                Text(PrivateRelay.title).fontWeight(.semibold)
                Caption(PrivateRelay.detail)
            }
            Spacer()
            Button(PrivateRelay.buttonTitle) { PrivateRelay.openSettings() }
                .buttonStyle(.borderedProminent)
        }
        .padding(12)
        .background(Color.orange.opacity(0.1), in: RoundedRectangle(cornerRadius: 8))
    }
}

struct LegacyBanner: View {
    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "arrow.triangle.2.circlepath").font(.title2).foregroundStyle(Color.accentColor)
            VStack(alignment: .leading, spacing: 2) {
                Text(L("C'è ancora il servizio della versione precedente", "The previous version's service is still installed"))
                    .fontWeight(.semibold)
                Caption(L("Ora DNS Pilot non ne ha più bisogno, e tenerli entrambi può creare conflitti. Le tue impostazioni sono già state importate.",
                          "DNS Pilot no longer needs it, and keeping both can cause conflicts. Your settings have already been imported."))
            }
            Spacer()
            Button(L("Rimuovi…", "Remove…")) { LegacyCleanup.run() }
                .buttonStyle(.borderedProminent)
        }
        .padding(12)
        .background(Color.accentColor.opacity(0.1), in: RoundedRectangle(cornerRadius: 8))
    }
}

struct ResultLine: View {
    let row: ResultRow
    let active: Bool
    let maxScore: Int
    var blocked = false
    @State private var showingInfo = false

    var body: some View {
        HStack(spacing: 10) {
            Circle()
                .fill(active ? Color.green : Color.secondary.opacity(0.25))
                .frame(width: 8, height: 8)
                .help(active ? L("In uso adesso", "In use now") : "")
            Text(row.displayName)
                .lineLimit(1)
                .frame(width: 140, alignment: .leading)
            Text(row.ip)
                .font(.system(.callout, design: .monospaced))
                .foregroundStyle(.secondary)
                .frame(width: 130, alignment: .leading)
            GeometryReader { g in
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.secondary.opacity(0.12))
                    if let s = row.score {
                        Capsule()
                            .fill(barColor(s))
                            .frame(width: max(5, g.size.width * CGFloat(s) / CGFloat(maxScore)))
                    }
                }
            }
            .frame(height: 6)
            HStack(spacing: 4) {
                Text(row.score.map { "\($0) ms" } ?? (blocked ? L("bloccato dalla rete", "blocked by network") : L("non risponde", "no answer")))
                    .monospacedDigit()
                    .foregroundStyle(row.score != nil ? Color.primary : (blocked ? Color.orange : Color.red))
                if blocked {
                    Button {
                        showingInfo.toggle()
                    } label: {
                        Image(systemName: "info.circle")
                    }
                    .buttonStyle(.borderless)
                    .help(L("Cosa significa?", "What does this mean?"))
                    .popover(isPresented: $showingInfo, arrowEdge: .trailing) {
                        BlockedInfo(row: row)
                    }
                }
            }
            .frame(width: 150, alignment: .trailing)
        }
    }

    private func barColor(_ s: Int) -> Color {
        s <= 20 ? .green : (s <= 50 ? .yellow : .orange)
    }
}

/// Spiegazione mostrata dal pulsante (i) accanto a "bloccato dalla rete".
struct BlockedInfo: View {
    let row: ResultRow

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(L("Perché \(row.ip) è bloccato?", "Why is \(row.ip) blocked?")).font(.headline)
            Text(L("L'altro indirizzo di \(row.displayName) risponde, quindi il servizio funziona: è qualcosa tra il tuo Mac e Internet a fermare questo indirizzo. Le cause più comuni:",
                   "\(row.displayName)'s other address answers, so the service works: something between your Mac and the Internet is stopping this address. The most common causes:"))
                .fixedSize(horizontal: false, vertical: true)
            VStack(alignment: .leading, spacing: 6) {
                bullet(L("Il router o l'operatore usa questo indirizzo internamente. Succede spesso con 1.1.1.1 su alcuni modem e sulle connessioni FWA o mobili.",
                         "Your router or provider uses this address internally. It often happens with 1.1.1.1 on some routers and on FWA or mobile connections."))
                bullet(L("L'operatore devia o filtra le richieste DNS verso server esterni.",
                         "Your provider redirects or filters DNS requests to outside servers."))
                bullet(L("Un firewall, un filtro famiglia o una rete aziendale, scolastica o pubblica blocca i DNS esterni.",
                         "A firewall, parental filter or a company, school or public network blocks outside DNS."))
                bullet(L("Una VPN o un'app di sicurezza intercetta il traffico DNS.",
                         "A VPN or security app intercepts DNS traffic."))
            }
            Divider()
            Text(L("Cosa fare: niente. DNS Pilot userà l'altro indirizzo dello stesso provider, che funziona allo stesso modo. Se vuoi capirne di più, puoi chiedere all'assistenza del tuo operatore.",
                   "What to do: nothing. DNS Pilot will use the provider's other address, which works the same way. To find out more, you can ask your provider's support."))
                .font(.callout)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(16)
        .frame(width: 360)
    }

    private func bullet(_ text: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            Text("•")
            Text(text).fixedSize(horizontal: false, vertical: true)
        }
        .font(.callout)
    }
}

// MARK: - Server

struct ServersPane: View {
    @EnvironmentObject var store: Store
    @State private var showingAdd = false

    var body: some View {
        Form {
            Section(L("Filtri", "Filters")) {
                ForEach(Filter.allCases) { f in
                    Toggle(isOn: store.confBool(f.confKey, default: f.defaultOn, apply: true)) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(f.toggleTitle)
                            Caption(f.toggleDetail)
                        }
                    }
                }
                Toggle(isOn: store.confBool("INCLUDE_NETWORK_DNS", default: true, apply: true)) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(L("Considera anche i DNS del router o dell'operatore", "Also consider the router's or provider's DNS"))
                        Caption(L("Se disattivato, vengono proposti solo quando nessun altro risponde, ad esempio sul Wi-Fi di un hotel.",
                                  "If off, they're only suggested when nothing else answers, for example on hotel Wi-Fi."))
                    }
                }
            }

            Section {
                ForEach(store.resolvers) { r in
                    ResolverRow(resolver: r)
                }
            } header: {
                HStack {
                    Text(L("Server confrontati", "Compared servers"))
                    Spacer()
                    Button {
                        showingAdd = true
                    } label: {
                        Label(L("Aggiungi DNS personalizzato", "Add custom DNS"), systemImage: "plus")
                    }
                }
            }
        }
        .formStyle(.grouped)
        .frame(width: 620, height: 580)
        .sheet(isPresented: $showingAdd) {
            AddResolverSheet().environmentObject(store)
        }
    }
}

struct ResolverRow: View {
    @EnvironmentObject var store: Store
    let resolver: Resolver

    var body: some View {
        let excluded = store.isExcludedByFilters(resolver)
        HStack(spacing: 10) {
            Toggle("", isOn: Binding(get: { resolver.enabled },
                                     set: { store.setResolver(resolver.name, enabled: $0) }))
                .labelsHidden()
                .toggleStyle(.checkbox)
            VStack(alignment: .leading, spacing: 2) {
                Text(resolver.name.replacingOccurrences(of: "-", with: " "))
                Text(resolver.ips.joined(separator: "  ·  "))
                    .font(.caption.monospaced())
                    .foregroundStyle(.secondary)
            }
            Spacer()
            ForEach(resolver.tags, id: \.self) { t in
                if let f = Filter(rawValue: t) { TagBadge(filter: f) }
            }
            Text(store.bestScore(for: resolver).map { "\($0) ms" } ?? (excluded ? L("filtrato", "filtered") : "—"))
                .monospacedDigit()
                .foregroundStyle(.secondary)
                .frame(width: 64, alignment: .trailing)
            Button {
                store.removeResolver(resolver.name)
            } label: {
                Image(systemName: "minus.circle")
            }
            .buttonStyle(.borderless)
            .help(L("Rimuovi dall'elenco", "Remove from the list"))
        }
        .opacity(resolver.enabled && !excluded ? 1 : 0.5)
    }
}

struct TagBadge: View {
    let filter: Filter

    var body: some View {
        Label(filter.label, systemImage: filter.symbol)
            .font(.caption2.weight(.medium))
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(filter.color.opacity(0.15), in: Capsule())
            .foregroundStyle(filter.color)
            .help(L("Questo DNS blocca: ", "This DNS blocks: ") + filter.longLabel.lowercased())
    }
}

struct AddResolverSheet: View {
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var primary = ""
    @State private var secondary = ""
    @State private var blocks: Set<Filter> = []
    @State private var error: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(L("Aggiungi un DNS personalizzato", "Add a custom DNS")).font(.headline)
            Form {
                TextField(L("Nome", "Name"), text: $name, prompt: Text(L("Es. NextDNS", "E.g. NextDNS")))
                TextField(L("DNS primario", "Primary DNS"), text: $primary, prompt: Text(L("Es. 45.90.28.0", "E.g. 45.90.28.0")))
                TextField(L("DNS secondario", "Secondary DNS"), text: $secondary, prompt: Text(L("Facoltativo", "Optional")))
                Section(L("Questo DNS blocca", "This DNS blocks")) {
                    ForEach(Filter.allCases) { f in
                        Toggle(f.longLabel, isOn: Binding(
                            get: { blocks.contains(f) },
                            set: { on in if on { blocks.insert(f) } else { blocks.remove(f) } }
                        ))
                    }
                }
            }
            if let error = error {
                Text(error).foregroundStyle(.red).font(.callout)
            }
            HStack {
                Spacer()
                Button(L("Annulla", "Cancel"), role: .cancel) { dismiss() }
                    .keyboardShortcut(.cancelAction)
                Button(L("Aggiungi", "Add")) { add() }
                    .keyboardShortcut(.defaultAction)
                    .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty || primary.trimmingCharacters(in: .whitespaces).isEmpty)
            }
        }
        .padding(20)
        .frame(width: 400)
    }

    private func add() {
        let cleanName = name.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: " ", with: "-")
        let ips = [primary, secondary].map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        let tags = Filter.allCases.filter { blocks.contains($0) }.map(\.rawValue)
        if let message = store.addResolver(Resolver(name: cleanName, ips: ips, tags: tags, enabled: true)) {
            error = message
        } else {
            dismiss()
        }
    }
}

// MARK: - Impostazioni (tutte in una scheda)

struct PreferencesPane: View {
    @EnvironmentObject var store: Store
    @AppStorage("showInMenuBar") private var showInMenuBar = true
    @AppStorage("showInDock") private var showInDock = false
    @AppStorage("showWindowAtLaunch") private var showWindowAtLaunch = true
    @State private var launchAtLogin = LoginItem.enabled
    @State private var loginError: String?
    @State private var manualDNS = ""
    @State private var confirmReset = false

    var body: some View {
        Form {
            Section(L("Lingua", "Language")) {
                Picker(L("Lingua dell'app", "App language"),
                       selection: Binding(get: { store.language }, set: { store.setLanguage($0) })) {
                    ForEach(AppLanguage.allCases) { lang in
                        Text(lang.title).tag(lang)
                    }
                }
                if AppLanguage.isItalian != AppLanguage.atLaunch {
                    HStack {
                        Caption(L("Alcuni pulsanti e menu di sistema cambiano lingua dopo il riavvio dell'app.",
                                  "Some system buttons and menus change language after restarting the app."))
                        Spacer()
                        Button(L("Riavvia ora", "Restart now")) { Relauncher.relaunch() }
                    }
                }
            }

            Section(L("Funzionamento", "How it works")) {
                Toggle(isOn: Binding(get: { store.autoSwitch }, set: { store.setAutoSwitch($0) })) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(L("Cerca e imposta automaticamente i DNS più veloci", "Automatically find and set the fastest DNS"))
                        Caption(store.autoSwitch
                                ? L("DNS Pilot misura da solo e cambia i DNS quando il guadagno è significativo.",
                                    "DNS Pilot measures on its own and switches DNS when the gain is significant.")
                                : L("I DNS cambiano solo quando lo decidi tu: avvia un controllo dal menu e conferma la proposta.",
                                    "DNS only changes when you decide: start a check from the menu and confirm the suggestion."))
                    }
                }
                if store.autoSwitch {
                    Picker(L("Ripeti le misure", "Measure again"), selection: store.confInt("INTERVAL_MIN", default: 60)) {
                        Text(L("Ogni 15 minuti", "Every 15 minutes")).tag(15)
                        Text(L("Ogni 30 minuti", "Every 30 minutes")).tag(30)
                        Text(L("Ogni ora", "Every hour")).tag(60)
                        Text(L("Ogni 2 ore", "Every 2 hours")).tag(120)
                        Text(L("Ogni 4 ore", "Every 4 hours")).tag(240)
                    }
                    Toggle(L("Avvisami quando i DNS cambiano", "Notify me when DNS changes"),
                           isOn: store.confBool("NOTIFY", default: true))
                    if !launchAtLogin {
                        Caption(L("La ricerca automatica funziona solo mentre DNS Pilot è aperta: attiva l'apertura al login.",
                                  "Automatic search only works while DNS Pilot is open: turn on Open at login."))
                    }
                }
                Stepper(value: store.confInt("MIN_GAIN_MS", default: 10), in: 1...200) {
                    LabeledContent(L("Conviene cambiare se più veloce di", "Worth switching if faster by"),
                                   value: "\(store.confIntValue("MIN_GAIN_MS", 10)) ms")
                }
                Stepper(value: store.confInt("MIN_GAIN_PCT", default: 30), in: 5...90, step: 5) {
                    LabeledContent(L("e almeno del", "and at least"), value: "\(store.confIntValue("MIN_GAIN_PCT", 30))%")
                }
            }

            Section("App") {
                Toggle(L("Apri DNS Pilot al login", "Open DNS Pilot at login"), isOn: $launchAtLogin)
                    .onChange(of: launchAtLogin) { value in
                        do { try LoginItem.set(value) } catch {
                            loginError = error.localizedDescription
                            launchAtLogin = LoginItem.enabled
                        }
                    }
                Toggle(L("Mostra questa finestra quando apri DNS Pilot", "Show this window when you open DNS Pilot"), isOn: $showWindowAtLaunch)
                Caption(L("All'avvio automatico con il login resta solo l'icona nella barra dei menu.",
                          "When it starts automatically at login, only the menu bar icon appears."))
                Toggle(L("Mostra l'icona nella barra dei menu", "Show icon in the menu bar"), isOn: $showInMenuBar)
                Toggle(L("Mostra sempre l'icona nel Dock", "Always show icon in the Dock"), isOn: $showInDock)
                    .onChange(of: showInDock) { _ in DockPolicy.apply() }
                Caption(L("Altrimenti l'icona nel Dock compare solo mentre questa finestra è aperta.",
                          "Otherwise the Dock icon only appears while this window is open."))
                if !showInMenuBar && !showInDock {
                    Caption(L("Senza icone, per tornare qui fai doppio clic su DNS Pilot nella cartella Applicazioni.",
                              "Without icons, double-click DNS Pilot in the Applications folder to come back here."))
                }
                if let loginError = loginError { Caption(loginError) }
            }

            Section("DNS") {
                if store.relayActive { RelayBanner() }
                LabeledContent(L("In uso adesso", "In use now"),
                               value: store.currentDNS.isEmpty ? "—" : store.currentDNS.joined(separator: ", "))
                HStack {
                    TextField(L("Imposta a mano", "Set manually"), text: $manualDNS, prompt: Text(L("Es. 1.0.0.1 8.8.8.8", "E.g. 1.0.0.1 8.8.8.8")))
                    Button(L("Applica", "Apply")) {
                        if store.applyManual(manualDNS) { manualDNS = "" }
                    }
                    .disabled(manualDNS.trimmingCharacters(in: .whitespaces).isEmpty)
                }
                Button(L("Torna ai DNS automatici della rete…", "Go back to the network's automatic DNS…")) { confirmReset = true }
            }

            Section(L("Precisione delle misure", "Measurement accuracy")) {
                Stepper(value: store.confInt("ROUNDS", default: 2), in: 1...5) {
                    LabeledContent(L("Giri di prova per server", "Test rounds per server"), value: "\(store.confIntValue("ROUNDS", 2))")
                }
                Stepper(value: store.confInt("TIMEOUT", default: 2), in: 1...5) {
                    LabeledContent(L("Attesa massima per risposta", "Maximum wait per answer"), value: "\(store.confIntValue("TIMEOUT", 2)) s")
                }
            }

            if Engine.legacyServiceInstalled {
                Section { LegacyBanner() }
            }
        }
        .formStyle(.grouped)
        .frame(width: 620, height: 640)
        .confirmationDialog(L("Tornare ai DNS automatici della rete?", "Go back to the network's automatic DNS?"),
                            isPresented: $confirmReset) {
            Button(L("Ripristina", "Restore")) { store.resetToNetworkDNS() }
        } message: {
            Text(L("Se attiva, la ricerca automatica verrà disattivata.", "If on, automatic search will be turned off."))
        }
    }
}

// MARK: - Registro

struct LogPane: View {
    @EnvironmentObject var store: Store

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if store.events.isEmpty {
                Text(L("Il registro è ancora vuoto.", "The log is still empty."))
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(Color(nsColor: .textBackgroundColor))
                    .clipShape(RoundedRectangle(cornerRadius: 6))
            } else {
                ScrollViewReader { proxy in
                    List(store.events.suffix(500)) { e in
                        HStack(alignment: .firstTextBaseline, spacing: 10) {
                            Image(systemName: e.isError ? "exclamationmark.circle.fill" : (e.isChange ? "arrow.left.arrow.right.circle.fill" : "circle.fill"))
                                .foregroundStyle(e.isError ? Color.red : (e.isChange ? Color.blue : Color.secondary.opacity(0.4)))
                                .font(e.isChange || e.isError ? .body : .system(size: 6))
                                .frame(width: 16)
                            Text(e.dateText)
                                .font(.system(size: 11, design: .monospaced))
                                .foregroundStyle(.secondary)
                                .frame(width: 140, alignment: .leading)
                            Text(e.message)
                                .font(.callout)
                                .fontWeight(e.isChange ? .semibold : .regular)
                                .textSelection(.enabled)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .id(e.id)
                    }
                    .onAppear { proxy.scrollTo(store.events.last?.id) }
                    .onChange(of: store.events.count) { _ in proxy.scrollTo(store.events.last?.id) }
                }
            }
            HStack {
                Button(L("Apri il registro completo in Console", "Open the full log in Console")) {
                    NSWorkspace.shared.open(URL(fileURLWithPath: Paths.log))
                }
                Spacer()
            }
        }
        .padding(20)
        .frame(width: 720, height: 480)
    }
}

// MARK: - Info

struct AboutPane: View {
    @EnvironmentObject var store: Store

    private var version: String {
        let info = Bundle.main.infoDictionary
        let short = info?["CFBundleShortVersionString"] as? String ?? "?"
        let build = info?["CFBundleVersion"] as? String ?? "?"
        return L("Versione \(short) (\(build))", "Version \(short) (\(build))")
    }

    var body: some View {
        VStack(spacing: 14) {
            Image(nsImage: NSApp.applicationIconImage)
                .resizable()
                .frame(width: 112, height: 112)
            VStack(spacing: 4) {
                Text("DNS Pilot").font(.title.weight(.semibold))
                Text(version).foregroundStyle(.secondary)
            }
            Text(L("Trova i DNS più veloci per la tua connessione e li imposta solo quando vuoi tu.",
                   "Finds the fastest DNS for your connection and sets them only when you want."))
                .multilineTextAlignment(.center)
                .frame(maxWidth: 380)
            Divider().frame(width: 280)
            Text(L("Illustrazione dell'icona: studiogstock", "Icon illustration: studiogstock"))
                .font(.callout)
                .foregroundStyle(.secondary)
            Text(LocalizedStringKey(L("Realizzato da Andrea Guida · [andreaguida.me](https://andreaguida.me)",
                                      "Made by Andrea Guida · [andreaguida.me](https://andreaguida.me)")))
                .font(.callout)
        }
        .padding(30)
        .frame(width: 620)
    }
}
