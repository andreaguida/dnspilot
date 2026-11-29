import SwiftUI
import AppKit
import ServiceManagement
import CoreServices
import UserNotifications

@main
struct DNSPilotApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @StateObject private var store = Store.shared
    @AppStorage("showInMenuBar") private var showInMenuBar = true

    var body: some Scene {
        MenuBarExtra(isInserted: $showInMenuBar) {
            MenuContent()
                .environmentObject(store)
        } label: {
            if let symbol = store.menuSymbol {
                Image(systemName: symbol)
            } else {
                Image(nsImage: AppIcons.menuBar)
            }
        }
        .menuBarExtraStyle(.menu)
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    /// Chiave della finestra di benvenuto: legata alla versione, così chi aveva
    /// una versione precedente la vede comunque una volta.
    private static let welcomeKey = "welcomeShown-2.2"

    private var launchedAtLogin = false

    func applicationWillFinishLaunching(_ notification: Notification) {
        // L'evento di apertura dice se macOS ci ha avviati come elemento di login
        let event = NSAppleEventManager.shared().currentAppleEvent
        launchedAtLogin = event?.eventID == AEEventID(kAEOpenApplication)
            && event?.paramDescriptor(forKeyword: AEKeyword(keyAEPropData))?.enumCodeValue == OSType(keyAELaunchedAsLogInItem)
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        UserDefaults.standard.register(defaults: ["showInMenuBar": true, "showInDock": false, "showWindowAtLaunch": true])
        _ = AppLanguage.atLaunch
        // Allinea anche i testi di sistema alla lingua scelta (vale dal prossimo avvio)
        AppLanguage.applyToSystemStrings(AppLanguage.current)
        AppIcons.follow()
        Notifier.setup()
        Store.shared.start()

        let defaults = UserDefaults.standard
        let firstRun = !defaults.bool(forKey: Self.welcomeKey)
        // Avvio automatico al login (o subito dopo l'accensione): resta solo nella barra dei menu
        let silent = launchedAtLogin || (LoginItem.enabled && ProcessInfo.processInfo.systemUptime < 180)

        // Un attimo di attesa: a ridosso dell'avvio macOS a volte non porta la finestra in primo piano
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) {
            if firstRun {
                defaults.set(true, forKey: Self.welcomeKey)
                WelcomeWindow.show()
            } else if Engine.legacyServiceInstalled {
                SettingsWindow.show(.settings)
            } else if !silent && defaults.bool(forKey: "showWindowAtLaunch") {
                SettingsWindow.show(.status)
            } else {
                DockPolicy.apply()
            }
        }
    }

    /// Doppio clic sull'app già aperta (utile se l'icona nella barra dei menu è nascosta).
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        SettingsWindow.show()
        return false
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }
}

// MARK: - Icona nel Dock: visibile solo mentre c'è una finestra aperta (salvo scelta diversa)

@MainActor
enum DockPolicy {
    static var alwaysShow: Bool { UserDefaults.standard.bool(forKey: "showInDock") }

    private static var windows: [NSWindow] {
        [SettingsWindow.window, WelcomeWindow.window].compactMap { $0 }
    }

    static func apply() {
        let anyVisible = windows.contains { $0.isVisible }
        NSApp.setActivationPolicy(alwaysShow || anyVisible ? .regular : .accessory)
    }

    static func windowWillShow() {
        if NSApp.activationPolicy() != .regular { NSApp.setActivationPolicy(.regular) }
        NSApp.activate(ignoringOtherApps: true)
    }

    static func windowWillClose(_ closing: NSWindow) {
        let othersVisible = windows.contains { $0 !== closing && $0.isVisible }
        if !alwaysShow && !othersVisible { NSApp.setActivationPolicy(.accessory) }
    }

    /// Da chiamare per ogni finestra dell'app, così alla chiusura il Dock si aggiorna.
    static func track(_ window: NSWindow) {
        NotificationCenter.default.addObserver(forName: NSWindow.willCloseNotification, object: window, queue: .main) { note in
            guard let w = note.object as? NSWindow else { return }
            Task { @MainActor in DockPolicy.windowWillClose(w) }
        }
    }
}

@MainActor
enum Notifier {
    static func setup() {
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { _, _ in }
    }

    static func post(_ body: String) {
        let content = UNMutableNotificationContent()
        content.title = "DNS Pilot"
        content.body = body
        let request = UNNotificationRequest(identifier: UUID().uuidString, content: content, trigger: nil)
        UNUserNotificationCenter.current().add(request) { _ in }
    }
}

enum LoginItem {
    static var enabled: Bool { SMAppService.mainApp.status == .enabled }

    static func set(_ on: Bool) throws {
        if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
    }
}

/// Rimozione del servizio di sistema della versione 1.x, se presente.
/// È l'unico punto in cui serve la password, e solo per chi aveva la versione precedente.
@MainActor
enum LegacyCleanup {
    @discardableResult
    static func run() -> Bool {
        let command = [
            "launchctl bootout system/it.andreaguida.dnspilot 2>/dev/null",
            "rm -f /Library/LaunchDaemons/it.andreaguida.dnspilot.plist /usr/local/bin/dnspilot",
            "rm -rf /usr/local/etc/dnspilot /var/db/dnspilot /var/log/dnspilot.log /var/log/dnspilot.err",
            "true"
        ].joined(separator: "; ")
        let prompt = L("DNS Pilot deve rimuovere il servizio di sistema della versione precedente, che non serve più.",
                       "DNS Pilot needs to remove the system service from the previous version, which is no longer needed.")
        let source = "do shell script \"\(command)\" with prompt \"\(prompt)\" with administrator privileges"
        var error: NSDictionary?
        _ = NSAppleScript(source: source)?.executeAndReturnError(&error)
        Store.shared.refresh()
        return error == nil
    }
}

// MARK: - Icone: chiara con la modalità chiara, scura con quella scura

@MainActor
enum AppIcons {
    private static var observation: NSKeyValueObservation?

    static let menuBar: NSImage = {
        let image = NSImage(contentsOf: resource("MenuBarIcon.png"))
            ?? NSImage(systemSymbolName: "globe", accessibilityDescription: nil)
            ?? NSImage()
        image.size = NSSize(width: 18, height: 18)
        image.isTemplate = true
        return image
    }()

    /// Aggiorna l'icona del Dock e delle finestre quando cambia l'aspetto di macOS.
    static func follow() {
        update()
        observation = NSApp.observe(\.effectiveAppearance, options: [.new]) { _, _ in
            Task { @MainActor in AppIcons.update() }
        }
    }

    private static func update() {
        let dark = NSApp.effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
        if let image = NSImage(contentsOf: resource(dark ? "AppIcon-Dark.png" : "AppIcon-Light.png")) {
            NSApp.applicationIconImage = image
        }
    }

    private static func resource(_ name: String) -> URL {
        (Bundle.main.resourceURL ?? URL(fileURLWithPath: "/")).appendingPathComponent(name)
    }
}

// MARK: - Conferma dopo il controllo

@MainActor
enum ProposalAlert {
    static func present() {
        let store = Store.shared
        guard let p = store.proposal else { return }
        let alert = NSAlert()
        alert.icon = NSApp.applicationIconImage
        defer {
            // Con il Relay attivo i DNS scelti non verrebbero usati: lo si ricorda in fondo
            if store.relayActive {
                alert.informativeText += "\n\n⚠︎ " + PrivateRelay.title + ". " +
                    L("Finché resta attivo, i DNS impostati non vengono usati.", "While it's on, the DNS you set aren't used.")
            }
        }
        var applyButtonIsFirst = false
        var applyButtonIsSecond = false
        let useThese = L("Usa questi DNS", "Use these DNS")
        let notNow = L("Non ora", "Not now")

        if p.offline {
            alert.messageText = L("Nessuna connessione", "No connection")
            alert.informativeText = L("Collegati a una rete e ripeti il controllo.", "Connect to a network and check again.")
            alert.addButton(withTitle: "OK")
        } else if p.same {
            alert.messageText = L("Stai già usando i DNS più veloci", "You're already using the fastest DNS")
            let ms = p.currentMs.map { L(" in \($0) ms", " in \($0) ms") } ?? ""
            alert.informativeText = L("\(p.currentLabel) risponde\(ms). Non serve cambiare nulla.",
                                      "\(p.currentLabel) answers\(ms). There's nothing to change.")
            alert.addButton(withTitle: "OK")
        } else if p.currentDead {
            alert.messageText = L("I DNS in uso non rispondono", "Your current DNS servers don't answer")
            let ms = p.bestMs.map { L(", che risponde in \($0) ms", ", which answers in \($0) ms") } ?? ""
            alert.informativeText = L("Ti consiglio \(p.targetLabel)\(ms). Vuoi usarli?",
                                      "I suggest \(p.targetLabel)\(ms). Do you want to use them?")
            alert.addButton(withTitle: useThese)
            alert.addButton(withTitle: notNow)
            applyButtonIsFirst = true
        } else if p.worth {
            alert.messageText = L("Ho trovato DNS più veloci", "Faster DNS servers found")
            alert.informativeText = L(
                "\(p.targetLabel) risponde in \(p.bestMs ?? 0) ms, quelli in uso (\(p.currentLabel)) in \(p.currentMs ?? 0) ms. Vuoi passare ai più veloci?",
                "\(p.targetLabel) answers in \(p.bestMs ?? 0) ms, your current ones (\(p.currentLabel)) in \(p.currentMs ?? 0) ms. Switch to the faster ones?")
            alert.addButton(withTitle: useThese)
            alert.addButton(withTitle: notNow)
            applyButtonIsFirst = true
        } else {
            alert.messageText = L("I tuoi DNS vanno già bene", "Your DNS servers are already good")
            alert.informativeText = L(
                "\(p.targetLabel) è più veloce di soli \(p.gain ?? 0) ms: durante la navigazione non noteresti la differenza.",
                "\(p.targetLabel) is only \(p.gain ?? 0) ms faster: you wouldn't notice the difference while browsing.")
            alert.addButton(withTitle: "OK")
            alert.addButton(withTitle: L("Cambia comunque", "Switch anyway"))
            applyButtonIsSecond = true
        }

        NSApp.activate(ignoringOtherApps: true)
        let response = alert.runModal()
        if (applyButtonIsFirst && response == .alertFirstButtonReturn) ||
            (applyButtonIsSecond && response == .alertSecondButtonReturn) {
            store.applyProposal()
        }
    }
}

enum Relauncher {
    /// Riapre l'app: serve perché anche i testi di sistema cambino lingua.
    @MainActor
    static func relaunch() {
        let path = Bundle.main.bundlePath.replacingOccurrences(of: "'", with: "'\\''")
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/bin/sh")
        p.arguments = ["-c", "sleep 1; /usr/bin/open '\(path)'"]
        try? p.run()
        NSApp.terminate(nil)
    }
}
