<p align="center">
  <img src="Resources/AppIcon-Light.png" width="160" alt="DNS Pilot icon">
</p>

<h1 align="center">DNS Pilot</h1>

<p align="center">
  A macOS menu bar app that finds the fastest DNS servers for your network.<br>
  <a href="#english">English</a> · <a href="#italiano">Italiano</a>
</p>

<p align="center">
  <a href="../../releases/latest"><b>⬇︎ Download the latest version</b></a>
</p>

<p align="center">
  <img src="docs/screenshots/status.png" width="620" alt="DNS Pilot status window with the latest check ranking">
</p>

---

## English

DNS Pilot is a lightweight menu bar app for macOS. It measures the main public DNS servers right on your network, including Cloudflare, Google, Quad9 and OpenDNS. It suggests the fastest ones and applies them only after you confirm, or it can switch automatically when the speed gain is significant.

### Features

- Measures each address of each provider separately, so if your network blocks one (as happens with 1.1.1.1 on some connections) the other one is used
- Suggests the fastest DNS and applies them only when you confirm
- Optional automatic mode, with thresholds so it doesn't switch for a few milliseconds
- Filters to include or exclude servers that block ads, adult websites or malware
- Custom DNS servers
- Warns you when iCloud Private Relay is on, because it bypasses the system DNS
- No password and no background system service: it runs with your user permissions
- English and Italian, following your macOS language, with a manual choice in Settings

### Download and install

1. Download `DNS-Pilot-0.8.2.dmg` from the [Releases](../../releases/latest) page.
2. Open the DMG and drag **DNS Pilot** onto the **Applications** folder.
3. Open DNS Pilot from Applications.

**First launch.** The app isn't signed with an Apple Developer certificate yet, so macOS blocks it the first time with a message saying it can't verify the developer. To open it:

1. Click **Done** in the warning.
2. Open **System Settings → Privacy & Security**, scroll down and click **Open Anyway** next to the DNS Pilot message.
3. Confirm with **Open Anyway** and enter your Mac password or use Touch ID.

You only need to do this once. Alternatively, run this in Terminal after copying the app to Applications:

```bash
xattr -dr com.apple.quarantine "/Applications/DNS Pilot.app"
```

### Requirements

- macOS 13 Ventura or later, Apple Silicon or Intel
- An administrator account (macOS doesn't let standard accounts change DNS)

### Build from source

You need Xcode or the Command Line Tools (`xcode-select --install`). Then run:

```bash
bash build.sh
```

The script compiles a universal app into `build/` and offers to copy it to Applications. `scripts/make-dmg.sh` creates the DMG. The GitHub Actions workflow in `.github/workflows` builds the app on every push and can sign and notarize it if you add an Apple Developer certificate as repository secrets (see `scripts/sign-and-notarize.sh`).

### Where it stores data

- Settings and servers: `~/Library/Application Support/DNS Pilot/`
- Log: `~/Library/Logs/DNS Pilot.log`

To uninstall, choose **Settings → Go back to the network's automatic DNS**, quit the app and move it to the Trash.

---

## Italiano

DNS Pilot è una piccola app per la barra dei menu di macOS. Misura i principali DNS pubblici direttamente sulla tua rete, tra cui Cloudflare, Google, Quad9 e OpenDNS. Ti propone i più veloci e li applica solo dopo la tua conferma, oppure può cambiarli da sola quando il guadagno di velocità è significativo.

### Funzioni

- Misura ogni indirizzo di ogni provider separatamente: se la tua rete ne blocca uno (come capita con 1.1.1.1 su alcune connessioni), si usa l'altro
- Propone i DNS più veloci e li applica solo quando confermi
- Modalità automatica facoltativa, con soglie per non cambiare per pochi millisecondi
- Filtri per includere o escludere i server che bloccano pubblicità, siti per adulti o malware
- DNS personalizzati
- Avvisa quando è attivo il Relay privato di iCloud, che scavalca i DNS di sistema
- Nessuna password e nessun servizio di sistema in background: funziona con i permessi del tuo account
- In italiano e in inglese, secondo la lingua di macOS, con scelta manuale nelle Impostazioni

### Scaricarla e installarla

1. Scarica `DNS-Pilot-0.8.2.dmg` dalla pagina [Releases](../../releases/latest).
2. Apri il DMG e trascina **DNS Pilot** nella cartella **Applicazioni**.
3. Apri DNS Pilot da Applicazioni.

**Prima apertura.** L'app non è ancora firmata con un certificato Apple Developer, quindi la prima volta macOS la blocca con un messaggio che dice che non può verificare lo sviluppatore. Per aprirla:

1. Fai clic su **Fine** nell'avviso.
2. Apri **Impostazioni di Sistema → Privacy e sicurezza**, scorri in basso e fai clic su **Apri comunque** accanto al messaggio su DNS Pilot.
3. Conferma con **Apri comunque** e inserisci la password del Mac o usa Touch ID.

Basta farlo una volta sola. In alternativa, dopo aver copiato l'app in Applicazioni, lancia questo comando nel Terminale:

```bash
xattr -dr com.apple.quarantine "/Applications/DNS Pilot.app"
```

### Requisiti

- macOS 13 Ventura o successivo, Apple Silicon o Intel
- Un account amministratore (macOS non permette agli account standard di cambiare i DNS)

### Compilarla dai sorgenti

Servono Xcode oppure i Command Line Tools (`xcode-select --install`). Poi lancia:

```bash
bash build.sh
```

Lo script compila un'app universale nella cartella `build/` e propone di copiarla in Applicazioni. `scripts/make-dmg.sh` crea il DMG. Il workflow di GitHub Actions in `.github/workflows` compila l'app a ogni push e può firmarla e notarizzarla se aggiungi un certificato Apple Developer tra i segreti del repository (vedi `scripts/sign-and-notarize.sh`).

### Dove salva i dati

- Impostazioni e server: `~/Library/Application Support/DNS Pilot/`
- Registro: `~/Library/Logs/DNS Pilot.log`

Per disinstallarla scegli **Impostazioni → Torna ai DNS automatici della rete**, esci dall'app e spostala nel Cestino.

---

## Screenshots · Schermate

<table>
  <tr>
    <td align="center"><img src="docs/screenshots/menu.png" alt="Menu bar menu"><br><sub>Menu bar · Barra dei menu</sub></td>
    <td align="center"><img src="docs/screenshots/servers.png" alt="Servers and filters"><br><sub>Servers and filters · Server e filtri</sub></td>
  </tr>
  <tr>
    <td align="center"><img src="docs/screenshots/settings.png" alt="Settings"><br><sub>Settings · Impostazioni</sub></td>
    <td align="center"><img src="docs/screenshots/log.png" alt="Log"><br><sub>Log · Registro</sub></td>
  </tr>
  <tr>
    <td align="center"><img src="docs/screenshots/about.png" alt="About"><br><sub>About · Info</sub></td>
    <td></td>
  </tr>
</table>

---

## Credits · Crediti

- Built with [Claude](https://claude.ai) by Anthropic · Realizzata con [Claude](https://claude.ai) di Anthropic
- Icon illustration by studiogstock · Illustrazione dell'icona di studiogstock
- Made by · Realizzata da [Andrea Guida](https://andreaguida.me)
