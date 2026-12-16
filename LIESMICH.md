# N8Cord 0.4.5 – Discord fürs Nokia N8 (Text + Sprache)

Zwei Teile:

- **server/**: die Brücke `n8-discord` auf serverlele. Sie spricht mit Discord (Gateway, Bilder, Sprachkanäle mit der seit März 2026 vorgeschriebenen DAVE-Verschlüsselung) und mit dem N8 über eine eigene verschlüsselte Verbindung (Port 8571/TCP, X25519 + XSalsa20-Poly1305 wie bei N8MSG).
- **N8Cord.pro**: die App fürs N8 (Qt 4.7.4 / QtQuick 1.1, Symbian Belle-Stil).

Das Discord-Token liegt nur auf dem Server (`/var/lib/n8-discord/token`, nur für den Dienst lesbar). Das N8 sieht es nie.

> **Achtung:** Server-Schlüssel (`server/keys/`) und `src/serverkey.h` (mit Kopplungswort) sind nicht im Repo. Vor dem ersten Bauen im Ordner `server/` `npm install` und `node tools/genkeys.js` ausführen (siehe README.md). Diese Dateien nie weitergeben.

> **Risiko:** Discord verbietet inoffizielle Clients mit Benutzerkonten. Sperren sind selten, aber möglich. Die Brücke verhält sich wie ein normaler Browser-Client (kein Massen-Abruf, keine Automatik). Wer auf Nummer sicher gehen will, nimmt ein Zweitkonto.

## Neu in 0.4.5

Neues App-Symbol im Symbian-Belle-Stil (zwei glänzende Sprechblasen und ein Chrom-Mikrofon), als SVG Tiny ohne Bögen, damit Symbian es lädt. Bleibt das alte oder ein leeres Symbol stehen: App deinstallieren und neu installieren (Symbian hält Symbole im Zwischenspeicher).

## Neu in 0.4.4: Anmeldung mit einem einzigen Code

Das N8 zeigt nur noch **einen** QR-Code. Mit der iPhone-Kamera scannen, Safari öffnet `https://n8cord.serverlele.de/l/…`:
1. „In Discord öffnen“ tippen, in der Discord-App die Anmeldung bestätigen, zurück zu Safari.
2. Verlangt Discord ein Captcha, erscheint es direkt auf dieser Seite. Lösen, fertig – das N8 meldet sich selbst an.

Ersatzweg: Knopf „Code für die Discord-App“ am N8 zeigt den Discord-Code für „QR-Code scannen“ in der Discord-App. Kommt dann ein Captcha, zeigt das N8 wieder den iPhone-Code.

## Neu in 0.4.3: Captcha am iPhone

Verlangt Discord bei der QR-Anmeldung ein Captcha, zeigt das N8 einen **zweiten QR-Code**. Den mit der iPhone-Kamera scannen: Safari öffnet `https://n8cord.serverlele.de/c/…` mit dem Discord-Captcha. Du löst es selbst, danach meldet die Brücke das N8 von allein an. Die Seite ist nur mit dem Zufallsschlüssel aus dem QR erreichbar und nur 4 Minuten gültig.

Einrichtung im **Nginx Proxy Manager** (einmalig):
- Neuer Proxy-Host, Domain `n8cord.serverlele.de` (DNS-Eintrag auf 45.129.183.3 wie bei den anderen Subdomains).
- Scheme `http`, Forward Hostname/IP `45.129.183.3`, Port `8572`.
- Reiter SSL: Let's-Encrypt-Zertifikat anfordern, „Force SSL“ an.

Port 8572 bleibt nach außen zu (keine netcup-Regel nötig); install.sh lässt ihn in ufw nur für Docker-Netze (NPM) zu. Andere Adresse gewünscht: `N8CORD_CAPTCHA_URL` in `/etc/default/n8-discord` ändern, dann `systemctl restart n8-discord`.

## Neu in 0.4.0

- **Profile**: Profilbild in einer Nachricht antippen (oder Nachricht halten → „Profil von …“). Zeigt Status, Über mich, Rollen, gemeinsame Server; Knöpfe Nachricht, Freund hinzufügen/annehmen/entfernen.
- **Freunde** (Personen-Symbol unten auf „Direkt“): Online/Offline, offene Anfragen mit Ja/✕. Hinzufügen: Lupe auf „Direkt“, Benutzernamen tippen → „Als Freund hinzufügen“.
- **Erwähnungen** (@-Symbol unten auf „Direkt“ oder Mehr → Erwähnungen).
- **Suche** im Chat (Lupe unten): Begriff ins Eingabefeld, senden. Im Chat-Menü (drei Punkte) auch „In allen Kanälen suchen“.
- **Angeheftete Nachrichten**: Chat-Menü → Angeheftete Nachrichten; Nachricht halten → Anheften/Lösen.
- **Neuer Thread / Forumsbeitrag**: Chat-Menü → Neuen Thread starten, oder in der Thread-/Beitragsliste das Plus. Erste Zeile = Titel, darunter der Text.
- **Stummschalten / gelesen**: Server gedrückt halten → Alles gelesen / stummschalten; Kanal gedrückt halten → Threads, Neuer Thread, Angeheftet, Stummschalten.
- **Status-Text** unter Mehr (Feld unter „Status“).
- **Offline, wenn das N8 weg ist**: Ist die App 90 Sekunden nicht verbunden (beendet, kein Netz), stehst du bei Discord als offline da. Sobald das N8 wieder da ist, gilt dein gewählter Status.

## Neu in 0.3.1

- **Status-Punkt** an den Profilbildern in den Direktnachrichten (grün online, gelber Mond abwesend, rot bitte nicht stören, grau offline). Im DM-Chat steht der Status oben unter dem Namen. Braucht auch das Server-Update.

## Neu in 0.3.0

- **Lautsprecher**: Der Ton läuft jetzt direkt über Symbian mit voller Lautstärke. Auf der Sprach-Seite schaltet „Laut/Hörer“ zwischen Lautsprecher und Hörmuschel um.
- **Mikrofon lauter**: Standard-Verstärkung 300 % plus Automatik. Einstellbar unter Mehr → Mikro-Verstärkung.
- Server: Sprache braucht ausgehend TCP 2000–2100 und 8443 sowie UDP 50000–65535 (netcup-Firewall).

## Neu in 0.2.0

- **Emoji-Auswahl**: Smiley-Knopf links neben dem Eingabefeld (Zuletzt, Server-Emojis, alle Unicode-Gruppen). Getippte Kurzformen wie `:smile:` werden beim Senden umgewandelt. Reagieren: Nachricht halten → Reaktion → „Alle Emojis …“.
- **Fotos und Dateien senden**: Büroklammer-Knopf. „Foto“ verkleinert große Bilder auf 1600 px (spart Datenvolumen), „Datei (unverändert)“ schickt bis 8 MB wie sie ist.
- **Threads und Foren**: Foren öffnen als Beitragsliste, Kanäle mit Threads zeigen eine Zahl; Thread-Knopf unten rechts im Chat oder Kanal gedrückt halten.
- **Suche** (Lupe unter „Direkt“): Chats, Freunde (startet neue DM) und Serverkanäle.
- **Anrufe in Direktnachrichten** (Versuch): Hörer-Knopf unten rechts im DM-Chat. Eingehende Anrufe klingeln (Vibration) mit „Annehmen/Ablehnen“.
- **Token in der App**: Anmeldeseite → „Token eingeben“.
- **WLAN und Mobilfunk**: Die App nimmt das Ziel „Internet“ (WLAN wenn da, sonst Mobilfunk, wechselt selbst).

Update: `server/` wie unten hochladen und `bash install.sh`, dann App neu bauen und installieren (Deinstallieren nicht nötig).

## 1. Server einrichten (serverlele)

1. Ordner `server/` nach `/opt/n8/quellen/n8cord/` hochladen (WinSCP o. Ä.).
2. Als root:
   ```
   cd /opt/n8/quellen/n8cord
   bash install.sh
   ```
   Das Skript installiert bei Bedarf Node.js 22 (gebraucht: 22.12 oder neuer), kopiert alles nach `/opt/n8/discord`, legt den Dienst `n8-discord` an (Benutzer `n8discord`, Daten in `/var/lib/n8-discord`) und öffnet Port 8571/TCP in ufw (falls ufw aktiv ist).
3. Am Ende zeigt es die Prüfung: „davey … ok“ und „sharp … ok“ müssen da stehen, sonst gehen Sprache bzw. Bilder nicht.
4. Läuft eine Firewall beim Anbieter, dort **8571/TCP** freigeben. Nginx Proxy Manager wird nicht gebraucht (die Verbindung ist schon verschlüsselt).

Log: `journalctl -u n8-discord -f`. Update: neuen `server/`-Ordner hochladen, `bash install.sh` nochmal – Anmeldung und gekoppelte Geräte bleiben.

## 2. App bauen

Wie bei LiveNavi: `N8Cord.pro` in Qt Creator (Qt SDK 1.2.1, Ziel Symbian Belle/Qt 4.7.4) öffnen, Release bauen, SIS installieren. Server-Adresse und Server-Schlüssel stehen in `src/serverkey.h`, die `server/tools/genkeys.js` erzeugt (nicht im Repo). Andere Adresse ohne Neubau: Datei `E:\N8Cord\server.txt` mit `host:port`.

UID 0xE6F81AC0, Name „N8Cord“, Daten und Log in `E:\N8Cord\` (`log.txt`, nach Absturz `log_vorher.txt`).

## 3. Anmelden (QR-Code)

1. App starten. Sie koppelt sich automatisch mit dem Server und zeigt „Bei Discord anmelden“.
2. „QR-Code anzeigen“ antippen.
3. Am iPhone in der Discord-App: Profil (unten rechts) → QR-Code-Symbol oben → „QR-Code scannen“ → Code auf dem N8 scannen → am iPhone bestätigen.
4. Fertig: der Server bleibt angemeldet, auch nach Neustarts.

Klappt der QR-Weg nicht (z. B. Captcha), Token von Hand eintragen. Token holen: am PC im Browser discord.com/app öffnen und anmelden, F12 → Reiter „Netzwerk“ → F5 → im Filter `@me` eingeben → einen Eintrag anklicken → unter „Anfrage-Header“ den Wert von `authorization` kopieren. Dann entweder am Server `n8discord-token` ausführen und einfügen (bequemer), oder in der App „Token eingeben“. Das Token ist wie ein Passwort: niemandem schicken. Es wird ungültig, wenn du dich im Browser abmeldest – also den Browser-Tab einfach schließen. Abmelden: in der App unter Mehr → Abmelden, oder am Server `n8discord-logout`.

## Was geht

- **Direkt**: Direktnachrichten und Gruppen, ungelesen/Erwähnungen als Zähler.
- **Server**: Serverliste (Reihenfolge wie bei Discord), Kanäle nach Kategorien, wer in welchem Sprachkanal ist (grüner Ring = spricht).
- **Chat**: Text mit Formatierung, Emojis (Twemoji), eigene Emojis, Erwähnungen, Zitate, Code, Bilder und Anhänge, Link-Vorschauen, Sticker, Reaktionen, „tippt …“, neue Nachrichten live, ältere beim Hochscrollen. Senden, Antworten, Reagieren, Bearbeiten, Löschen, Text kopieren (Nachricht gedrückt halten). Bild antippen = groß ansehen.
- **Sprache**: Sprachkanal antippen → beitreten. Mikro an/aus, Hören aus, Lautstärke, Drücken-zum-Sprechen, Echo-Schutz (Mikro zu, solange andere reden – mit Kopfhörer ausschalten). Die grüne Leiste unten zeigt den Sprachkanal überall an. Sprache läuft weiter, wenn die App im Hintergrund ist; bricht die Verbindung zum N8 ab, hält der Server den Kanal noch 60 Sekunden.
- **Hinweise**: Banner + Vibration bei DMs und Erwähnungen, solange die App läuft (auch im Hintergrund: Zurück → „Im Hintergrund weiterlaufen“).
- **Mehr**: Status (online/abwesend/nicht stören/unsichtbar), Hinweise, Sprach-Einstellungen, Bilder-Cache leeren, Abmelden, Beenden.

## Was (noch) nicht geht

Video und Bildschirm teilen, neue Threads/Forenbeiträge anlegen (lesen und antworten geht), Hinweise bei beendeter App. Anrufe in DMs sind ein Versuch: Discord dokumentiert das für eigene Clients nicht, im Fehlerfall steht der Grund im Server-Log.

## Tonqualität

N8 ↔ Server: 16 kHz mono (IMA-ADPCM, 64 kbit/s), Server ↔ Discord: Opus 48 kHz. Über WLAN sauber; über 3G kann es ruckeln. Mit Kopfhörer klingt es am besten (dann Echo-Schutz ausschalten).

## Getestet (im Container, ohne echtes Discord)

- Verbindung App ↔ Brücke (Kopplung, falsches Kopplungswort wird abgelehnt), Bild-Abruf, ADPCM in App und Brücke bitgleich, Opus-Kodierung, Mischen und Senden der Sprache.
- Oberfläche mit einem Test-Server: Listen, Chat (Antworten, Senden, Menü, Bilder), Sprachkanal, Mehr, QR-Anmeldung.
- 0.2.0: Emoji-Auswahl, Foto-Upload (3000×2000-Bild → 1600 px, 27 KB), Threads/Forum, Suche, Token-Eingabe, Anruf-Knopf und eingehender Anruf.
- Nicht getestet: echtes Discord (aus dem Container gesperrt) und das N8 selbst. Bitte beim ersten Start `E:\N8Cord\log.txt` und `journalctl -u n8-discord` schicken, falls etwas hakt.
