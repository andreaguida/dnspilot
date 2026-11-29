import SwiftUI
import AppKit

/// Il menu della barra in alto, in stile classico macOS (come Viscosity).
struct MenuContent: View {
    @EnvironmentObject var store: Store

    var body: some View {
        Text(store.headline)
        Text(store.subline)
        if store.permissionError {
            Text(L("⚠︎ macOS non ha permesso di cambiare i DNS", "⚠︎ macOS did not allow changing the DNS"))
        }
        if store.relayActive {
            Text("⚠︎ " + PrivateRelay.title)
            Button(PrivateRelay.buttonTitle) { PrivateRelay.openSettings() }
        }

        Divider()

        Button(store.checking ? L("Controllo in corso…", "Checking…") : L("Controlla i DNS ora…", "Check DNS now…")) {
            store.checkNow()
        }
        .disabled(store.measuring)
        .keyboardShortcut("r")
        if let p = store.proposal, p.actionable {
            Button(L("Usa i consigliati: ", "Use suggested: ") + p.targetLabel + (p.bestMs.map { " (\($0) ms)" } ?? "")) {
                store.applyProposal()
            }
        }
        Toggle(L("Ricerca e cambio automatici", "Automatic search and switch"),
               isOn: Binding(get: { store.autoSwitch }, set: { store.setAutoSwitch($0) }))

        if !store.providers.isEmpty {
            Divider()
            Text(L("Server più veloci all'ultimo controllo", "Fastest servers at the last check"))
            ForEach(Array(store.providers.prefix(8))) { p in
                Toggle(isOn: Binding(
                    get: { store.activeProviderName == p.name },
                    set: { _ in store.useProvider(p) }
                )) {
                    Text("\(p.displayName)  —  " + (p.best.map { "\($0) ms" } ?? L("non risponde", "no answer")))
                }
                .disabled(p.best == nil)
            }
        }

        Divider()

        Button(L("Stato e classifica…", "Status and ranking…")) { SettingsWindow.show(.status) }
        Button(L("Impostazioni…", "Settings…")) { SettingsWindow.show(.settings) }
            .keyboardShortcut(",")
        Button(L("Informazioni su DNS Pilot", "About DNS Pilot")) { SettingsWindow.show(.about) }

        Divider()

        Button(L("Esci da DNS Pilot", "Quit DNS Pilot")) { NSApp.terminate(nil) }
            .keyboardShortcut("q")
    }
}
