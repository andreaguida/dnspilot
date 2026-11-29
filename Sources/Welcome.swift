import SwiftUI
import AppKit

/// Finestra mostrata alla prima apertura, con l'icona nel Dock.
@MainActor
enum WelcomeWindow {
    private static var controller: NSWindowController?

    static var window: NSWindow? { controller?.window }

    static func show() {
        if controller == nil {
            let host = NSHostingController(rootView: WelcomeView().environmentObject(Store.shared))
            host.sizingOptions = [.preferredContentSize]
            let window = NSWindow(contentViewController: host)
            window.styleMask = [.titled, .closable, .fullSizeContentView]
            window.titlebarAppearsTransparent = true
            window.titleVisibility = .hidden
            window.isMovableByWindowBackground = true
            window.isReleasedWhenClosed = false
            window.center()
            DockPolicy.track(window)
            controller = NSWindowController(window: window)
        }
        DockPolicy.windowWillShow()
        controller?.showWindow(nil)
        controller?.window?.makeKeyAndOrderFront(nil)
    }

    static func close() {
        controller?.window?.close()
    }
}

struct WelcomeView: View {
    @EnvironmentObject var store: Store
    @State private var launchAtLogin = LoginItem.enabled

    var body: some View {
        VStack(spacing: 18) {
            Image(nsImage: NSApp.applicationIconImage)
                .resizable()
                .frame(width: 128, height: 128)
                .padding(.top, 8)

            VStack(spacing: 6) {
                Text(L("Benvenuto in DNS Pilot", "Welcome to DNS Pilot"))
                    .font(.largeTitle.weight(.semibold))
                Text(L("Trova i DNS più veloci per la tua connessione.", "Finds the fastest DNS for your connection."))
                    .font(.title3)
                    .foregroundStyle(.secondary)
            }

            VStack(alignment: .leading, spacing: 14) {
                Feature(symbol: "gauge.with.dots.needle.67percent", color: .blue,
                        title: L("Misura i principali DNS", "Measures the main DNS servers"),
                        detail: L("Cloudflare, Google, Quad9 e molti altri, direttamente sulla tua rete.",
                                  "Cloudflare, Google, Quad9 and many more, right on your network."))
                Feature(symbol: "hand.thumbsup.fill", color: .green,
                        title: L("Decidi tu", "You decide"),
                        detail: L("I DNS cambiano solo quando confermi. Se preferisci, puoi attivare la ricerca automatica.",
                                  "DNS only changes when you confirm. If you prefer, you can turn on automatic search."))
                Feature(symbol: "menubar.rectangle", color: .purple,
                        title: L("Sempre a portata di mano", "Always within reach"),
                        detail: L("Trovi DNS Pilot nella barra dei menu, in alto a destra. Questa finestra e l'icona nel Dock spariscono quando la chiudi.",
                                  "You'll find DNS Pilot in the menu bar, top right. This window and the Dock icon go away when you close it."))
            }
            .frame(maxWidth: 440, alignment: .leading)

            Divider().frame(width: 440)

            VStack(alignment: .leading, spacing: 10) {
                Picker(L("Lingua", "Language"),
                       selection: Binding(get: { store.language }, set: { store.setLanguage($0) })) {
                    ForEach(AppLanguage.allCases) { lang in
                        Text(lang.title).tag(lang)
                    }
                }
                .frame(width: 300)
                Toggle(L("Apri DNS Pilot al login", "Open DNS Pilot at login"), isOn: $launchAtLogin)
                    .onChange(of: launchAtLogin) { value in
                        do { try LoginItem.set(value) } catch { launchAtLogin = LoginItem.enabled }
                    }
            }
            .frame(maxWidth: 440, alignment: .leading)

            HStack {
                Button(L("Più tardi", "Later")) { WelcomeWindow.close() }
                    .keyboardShortcut(.cancelAction)
                Spacer()
                Button(L("Controlla i DNS adesso", "Check DNS now")) {
                    WelcomeWindow.close()
                    SettingsWindow.show(.status)
                    store.checkNow()
                }
                .buttonStyle(.borderedProminent)
                .keyboardShortcut(.defaultAction)
            }
            .frame(maxWidth: 440)
        }
        .padding(32)
        .frame(width: 520)
    }
}

private struct Feature: View {
    let symbol: String
    let color: Color
    let title: String
    let detail: String

    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            Image(systemName: symbol)
                .font(.title2)
                .foregroundStyle(color)
                .frame(width: 30)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).fontWeight(.semibold)
                Text(detail).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}
