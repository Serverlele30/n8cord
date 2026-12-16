<p align="center">
  <img src="docs/symbol.png" width="120" alt="N8Cord-Symbol">
</p>

<h1 align="center">N8Cord</h1>

<p align="center">
  <b>Discord fürs Nokia N8</b> – Text-Chat und Sprachkanäle auf Symbian Belle, 2026.<br>
  Qt 4.7.4 / QtQuick 1.1 auf dem Handy, eine kleine Node.js-Brücke auf dem Server.
</p>

<p align="center">
  <img alt="Version" src="https://img.shields.io/badge/Version-0.4.5-5865F2">
  <img alt="Plattform" src="https://img.shields.io/badge/Symbian-Belle%20%2F%20Reborn-1a73e8">
  <img alt="Qt" src="https://img.shields.io/badge/Qt-4.7.4%20%C2%B7%20QtQuick%201.1-41cd52">
  <img alt="Node" src="https://img.shields.io/badge/Node.js-%E2%89%A5%2022.12-339933">
  <img alt="Lizenz" src="https://img.shields.io/badge/Lizenz-GPL--3.0-blue">
</p>

<p align="center">
  <img src="docs/vorschau.png" alt="N8Cord: Direktnachrichten, Kanäle, Chat, Sprachkanal, Einstellungen" width="100%">
  <br><sub>Testansicht mit einem Test-Server: Direkt · Kanäle · Chat · Sprachkanal · Mehr</sub>
</p>

> [!IMPORTANT]
> **Inoffizielles Hobby-Projekt.** N8Cord hat nichts mit Discord Inc. zu tun. Es ist weder offiziell noch von Discord unterstützt, geprüft oder empfohlen.
> Der Name „Discord“ wird nur verwendet, damit klar ist, mit welchem Dienst die App spricht. „Discord“ und das Discord-Logo sind Marken von Discord Inc.

---

## Inhalt

- [Was N8Cord kann](#was-n8cord-kann)
- [So funktioniert es](#so-funktioniert-es)
- [Ordner im Repo](#ordner-im-repo)
- [Schnellstart](#schnellstart)
  - [1. Schlüssel erzeugen](#1-schlüssel-erzeugen)
  - [2. Brücke auf dem Server](#2-brücke-auf-dem-server)
  - [3. App bauen](#3-app-bauen)
  - [4. Anmelden](#4-anmelden)
- [Firewall und Ports](#firewall-und-ports)
- [Fehlersuche](#fehlersuche)
- [Sicherheit und Risiko](#sicherheit-und-risiko)
- [Verwendete Bausteine](#verwendete-bausteine)
- [Lizenz](#lizenz)

## Was N8Cord kann

| Bereich | Funktionen |
|---|---|
| **Direkt** | Direktnachrichten und Gruppen, Zähler für Ungelesenes und Erwähnungen, Status-Punkte, Freunde (Anfragen annehmen, hinzufügen, entfernen), Erwähnungen |
| **Server** | Serverliste in Discord-Reihenfolge, Kanäle nach Kategorien, Threads und Foren, wer in welchem Sprachkanal ist, Stummschalten, „Alles gelesen“ |
| **Chat** | Formatierung, Emojis (Twemoji und Server-Emojis), Erwähnungen, Zitate, Code, Bilder, Anhänge, Link-Vorschauen, Sticker, Reaktionen, „tippt …“, Antworten, Bearbeiten, Löschen, Anheften, Suche, Fotos und Dateien senden |
| **Sprache** | Sprachkanäle mit Discords Ende-zu-Ende-Verschlüsselung (DAVE), Mikro an/aus, Hören aus, Lautstärke, Drücken-zum-Sprechen, Echo-Schutz, Laut/Hörmuschel, läuft im Hintergrund weiter |
| **Anrufe** | Anrufe in Direktnachrichten (experimentell), eingehende Anrufe mit Vibration |
| **Profil** | Profile mit Status, „Über mich“, Rollen und gemeinsamen Servern; eigener Status und Status-Text |
| **Komfort** | Hinweis-Banner und Vibration bei DMs und Erwähnungen, Eingabe direkt im Feld (geteilter Bildschirm statt Vollbild-Tastatur), WLAN und Mobilfunk mit automatischem Wechsel, Offline bei Discord, sobald das N8 90 Sekunden weg ist |
| **Anmeldung** | Ein QR-Code am N8, mit der iPhone-Kamera scannen, in der Discord-App bestätigen; ein mögliches Captcha löst man auf derselben Seite |

Noch nicht dabei: Video und Bildschirm teilen sowie Hinweise bei beendeter App.

## So funktioniert es

```
┌────────────────────┐  eigenes Protokoll „N8D1“   ┌────────────────────────┐   Gateway, REST,   ┌───────────┐
│  Nokia N8          │  X25519 + XSalsa20-Poly1305 │  Brücke n8-discord     │   Sprache (DAVE)   │           │
│  N8Cord (Qt/QML)   │ ◄─────── TCP 8571 ────────► │  Node.js auf dem VPS   │ ◄────────────────► │  Discord  │
│  Ton: IMA-ADPCM    │                             │  Opus 48 kHz ↔ ADPCM   │                    │           │
└────────────────────┘                             └────────────────────────┘                    └───────────┘
```

- Das N8 kann weder modernes TLS noch Discords Gateway, Opus oder DAVE. Das erledigt die **Brücke**. Sie verkleinert Bilder, rendert Nachrichten vor und wandelt Ton um.
- App und Brücke sprechen über eine eigene, verschlüsselte Verbindung. Der öffentliche Schlüssel der Brücke ist fest in die App eingebaut (Schutz gegen Man-in-the-Middle), ein neues Gerät koppelt sich einmalig mit einem Kopplungswort.
- Das **Discord-Token bleibt auf dem Server** (`/var/lib/n8-discord/token`, nur für den Dienst lesbar). Das N8 sieht es nie.
- Ton zwischen N8 und Brücke: 16 kHz mono IMA-ADPCM (64 kbit/s). Zwischen Brücke und Discord: Opus 48 kHz.

## Ordner im Repo

```
N8Cord.pro            Qt-Projekt der App (Symbian Belle)
qml.qrc               Ressourcen-Liste (nach neuen QML-Dateien neu erzeugen)
src/                  C++: Verbindung, Ton (Symbian-Audio), Bilder, Upload, Log, Krypto
  serverkey.example.h Vorlage; echte serverkey.h erzeugt genkeys.js (nicht im Repo)
qml/                  Oberfläche: pages/, components/, js/, icons/
icons-src/            SVG-Quellen der Symbole
tools/make_icons.py   SVG → PNG für qml/icons
N8Cord.svg            App-Symbol (SVG Tiny)
server/               Brücke n8-discord
  bridge.js           Einstieg
  lib/                Discord (dc.js), Sprache (voice.js, audio.js), Protokoll (proto.js),
                      Darstellung (render.js), Medien, QR-Anmeldung, Captcha-Seite
  tools/genkeys.js    erzeugt Server-Schlüssel, Kopplungswort und src/serverkey.h
  install.sh          richtet Dienst, Benutzer und Firewall ein
LIESMICH.md           ausführliche Anleitung und Änderungen je Version
```

## Schnellstart

### 1. Schlüssel erzeugen

Der private Server-Schlüssel gehört **nicht** ins Repo. Vor dem ersten Bauen:

```sh
cd server
npm install
node tools/genkeys.js <server-ip> 8571
```

Das legt `server/keys/server.key`, `server/keys/pair.txt` und `src/serverkey.h` an (alle drei stehen in `.gitignore`).
Läuft schon eine Brücke, nimm stattdessen deren vorhandene `keys/` und die passende `serverkey.h`, sonst muss jedes N8 neu gekoppelt werden.

### 2. Brücke auf dem Server

Ordner `server/` (mit `keys/`) auf den Server kopieren, dann als root:

```sh
cd /opt/n8/quellen/n8cord
bash install.sh
```

Das Skript installiert bei Bedarf Node.js 22, legt den Benutzer `n8discord` und den Dienst `n8-discord` an (Daten in `/var/lib/n8-discord`) und öffnet Port 8571/TCP in ufw. Am Ende müssen „davey … ok“ und „sharp … ok“ erscheinen.
Update: neuen Ordner hochladen und `bash install.sh` erneut ausführen. Anmeldung und gekoppelte Geräte bleiben erhalten.

### 3. App bauen

`N8Cord.pro` in Qt Creator öffnen (Qt SDK 1.2.1, Ziel **Symbian Belle**, Qt 4.7.4, Qt Mobility 1.2), **Release** bauen und die SIS aufs N8 installieren.

- UID `0xE6F81AC0` (Testbereich, selbstsigniert), Fähigkeiten: NetworkServices, UserEnvironment, LocalServices
- Daten und Log in `E:\N8Cord\` (`log.txt`, nach einem Absturz `log_vorher.txt`)
- Andere Server-Adresse ohne Neubau: Datei `E:\N8Cord\server.txt` mit `host:port`

### 4. Anmelden

1. App starten. Sie koppelt sich mit der Brücke und zeigt einen QR-Code.
2. Code mit der iPhone-Kamera scannen, „In Discord öffnen“ tippen, in der Discord-App bestätigen.
3. Verlangt Discord ein Captcha, erscheint es auf derselben Seite. Lösen, fertig.

Ersatzweg: Knopf „Code für die Discord-App“ zeigt den Code für „QR-Code scannen“ in der Discord-App.
Für die Anmeldeseite braucht die Brücke einen HTTPS-Proxy auf Port 8572 (z. B. Nginx Proxy Manager), Adresse über `N8CORD_CAPTCHA_URL` in `/etc/default/n8-discord`. Details in der [LIESMICH.md](LIESMICH.md).

## Firewall und Ports

| Richtung | Port | Wofür |
|---|---|---|
| eingehend | 8571/TCP | N8 ↔ Brücke |
| intern | 8572/TCP | Anmelde-/Captcha-Seite hinter dem HTTPS-Proxy (nicht nach außen öffnen) |
| ausgehend | 443/TCP | Discord Gateway, API, Bilder |
| ausgehend | 2053, 2083, 2087, 2096, 8443/TCP | Discord-Sprachserver (WebSocket) |
| ausgehend | 50000–65535/UDP | Sprachdaten |

Hat der Anbieter eine eigene Firewall (z. B. netcup SCP), müssen die ausgehenden Sprach-Ports dort freigegeben sein, sonst bricht Sprache mit Code 4006 oder einem Timeout ab.

## Fehlersuche

- **Server-Log:** `journalctl -u n8-discord -f`
- **App-Log:** `E:\N8Cord\log.txt`, nach einem Absturz `E:\N8Cord\log_vorher.txt`
- **Altes oder leeres Symbol:** App deinstallieren und neu installieren (Symbian speichert Symbole zwischen).
- **Abmelden:** in der App unter Mehr → Abmelden oder am Server `n8discord-logout`.

## Sicherheit und Risiko

- `server/keys/`, `src/serverkey.h`, das Discord-Token und Logs gehören nie ins Repo.
- Discord erlaubt inoffizielle Clients mit Benutzerkonten nicht. Sperren sind selten, aber möglich. Die Brücke verhält sich wie ein normaler Browser-Client (kein Massen-Abruf, keine Automatik). Wer sicher gehen will, nimmt ein Zweitkonto.
- N8Cord ist ein privates, inoffizielles Projekt und steht in keiner Verbindung zu Discord Inc. Es ist nicht offiziell und wird von Discord weder unterstützt noch geprüft. Der Name „Discord“ dient nur dazu, verständlich zu machen, wofür die App da ist. „Discord“ ist eine Marke von Discord Inc.

## Verwendete Bausteine

| Baustein | Wofür | Lizenz |
|---|---|---|
| [TweetNaCl](https://tweetnacl.cr.yp.to/) (`src/tweetnacl.c`, npm `tweetnacl`) | Verschlüsselung App ↔ Brücke | Public Domain / Unlicense |
| [@discordjs/voice](https://github.com/discordjs/discord.js) | Sprachverbindung | Apache-2.0 |
| [@snazzah/davey](https://github.com/Snazzah/davey) | DAVE-Ende-zu-Ende-Verschlüsselung | MIT |
| [opusscript](https://github.com/abalabahaha/opusscript) | Opus-Kodierung | MIT |
| [sharp](https://sharp.pixelplumbing.com/) | Bilder verkleinern | Apache-2.0 |
| [ws](https://github.com/websockets/ws), [qrcode](https://github.com/soldair/node-qrcode) | WebSocket, QR-Codes | MIT |
| [Twemoji](https://github.com/jdecked/twemoji) | Emoji-Grafiken (zur Laufzeit geladen) | CC-BY 4.0 |

Ausführliche Anleitung, Änderungen je Version und Testnotizen: **[LIESMICH.md](LIESMICH.md)**.

## Lizenz

N8Cord (App und Brücke) steht unter der **[GNU General Public License v3.0](LICENSE)**.
Du darfst den Code nutzen, ändern und weitergeben. Wer eine veränderte Version weitergibt, muss deren Quellcode ebenfalls unter der GPL-3.0 offenlegen.
Die verwendeten Bausteine behalten ihre eigenen Lizenzen (siehe Tabelle oben).

© 2026 Serverlele30
