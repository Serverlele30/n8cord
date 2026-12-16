#!/bin/bash
# n8-discord auf serverlele einrichten (Debian/Ubuntu). Als root ausführen:
#   bash install.sh
# Nochmal ausführen = Update (Token, Geräte und Bilder-Cache bleiben).
set -e
DIR=/opt/n8/discord
SRC="$(cd "$(dirname "$0")" && pwd)"
PORT=8571

echo "== Node.js (gebraucht: 22.12 oder neuer)"
NEED=1
if command -v node >/dev/null 2>&1; then
    V=$(node -p 'process.versions.node.split(".").map(Number).reduce((a,b,i)=>a+b*[1e6,1e3,1][i],0)')
    [ "$V" -ge 22012000 ] && NEED=0
fi
if [ $NEED = 1 ]; then
    echo "Node.js fehlt oder ist zu alt – installiere Node 22 von NodeSource"
    apt-get install -y -q ca-certificates curl gnupg >/dev/null
    curl -fsSL https://deb.nodesource.com/setup_22.x | bash - >/dev/null
    apt-get install -y -q nodejs >/dev/null
fi
echo "Node $(node -v) unter $(command -v node)"

echo "== Benutzer und Dateien nach $DIR"
id n8discord >/dev/null 2>&1 || useradd --system --home /var/lib/n8-discord --shell /usr/sbin/nologin n8discord
mkdir -p "$DIR/lib" "$DIR/keys" "$DIR/tools"
install -m 644 "$SRC/bridge.js" "$SRC/package.json" "$DIR/"
[ -f "$SRC/package-lock.json" ] && install -m 644 "$SRC/package-lock.json" "$DIR/"
install -m 644 "$SRC"/lib/*.js "$DIR/lib/"
install -m 644 "$SRC"/lib/*.json "$DIR/lib/"
install -m 644 "$SRC"/tools/*.js "$DIR/tools/"
sed -i 's/\r$//' "$DIR"/*.js "$DIR"/lib/*.js
# Schlüssel nur beim ersten Mal (oder wenn neue mitkommen) – passen zur App im selben ZIP
install -m 640 -g n8discord "$SRC/keys/server.key" "$DIR/keys/server.key"
install -m 640 -g n8discord "$SRC/keys/pair.txt" "$DIR/keys/pair.txt"
chmod 750 "$DIR/keys"; chgrp n8discord "$DIR/keys"

echo "== Pakete (npm, dauert beim ersten Mal 1–2 Minuten)"
cd "$DIR"
if [ -f package-lock.json ]; then npm ci --omit=dev --no-audit --no-fund --loglevel=error; else npm install --omit=dev --no-audit --no-fund --loglevel=error; fi

echo "== Dienst"
install -m 644 "$SRC/n8-discord.service" /etc/systemd/system/n8-discord.service
sed -i 's/\r$//' /etc/systemd/system/n8-discord.service
NODEBIN=$(readlink -f "$(command -v node)")
case "$NODEBIN" in
    /root/*|/home/*)
        # z. B. nvm: der Dienst-Benutzer darf nicht in /root – Programm nach /opt/n8/discord kopieren
        install -m 755 "$NODEBIN" "$DIR/node"
        NODEBIN="$DIR/node"
        echo "Node aus $(dirname "$(command -v node)") nach $NODEBIN kopiert (Dienst darf nicht in /root)";;
esac
sed -i "s#^ExecStart=.*#ExecStart=$NODEBIN $DIR/bridge.js#" /etc/systemd/system/n8-discord.service
[ -f /etc/default/n8-discord ] || cat > /etc/default/n8-discord <<EOF2
# Einstellungen für n8-discord (nach Änderung: systemctl restart n8-discord)
N8CORD_PORT=$PORT
N8CORD_HOST=0.0.0.0
# Discord-Build-Nummer fest vorgeben, falls die automatische Erkennung scheitert:
#N8CORD_BUILD=470000
EOF2
# Captcha-Seite (fürs iPhone) läuft über den Nginx Proxy Manager
grep -q "^N8CORD_CAPTCHA_URL=" /etc/default/n8-discord || {
    echo "# HTTPS-Adresse der Captcha-Seite (NPM-Proxy-Host → Port 8572)" >> /etc/default/n8-discord
    echo "N8CORD_CAPTCHA_URL=https://n8cord.serverlele.de" >> /etc/default/n8-discord
}

cat > /usr/local/bin/n8discord-token <<EOF2
#!/bin/sh
# Discord-Token von Hand eintragen (falls die QR-Anmeldung am N8 nicht klappt)
systemctl start n8-discord 2>/dev/null; sleep 1
runuser -u n8discord -- env N8CORD_STATE=/var/lib/n8-discord $NODEBIN $DIR/bridge.js --token && systemctl restart n8-discord
EOF2
cat > /usr/local/bin/n8discord-logout <<EOF2
#!/bin/sh
# Discord-Anmeldung auf dem Server löschen
runuser -u n8discord -- env N8CORD_STATE=/var/lib/n8-discord $NODEBIN $DIR/bridge.js --logout
systemctl restart n8-discord
EOF2
chmod 755 /usr/local/bin/n8discord-token /usr/local/bin/n8discord-logout

systemctl daemon-reload
systemctl enable n8-discord >/dev/null 2>&1
systemctl restart n8-discord

echo "== Firewall"
if command -v ufw >/dev/null 2>&1 && ufw status | grep -q "Status: active"; then
    ufw allow $PORT/tcp >/dev/null && echo "ufw: Port $PORT/tcp offen"
    # Captcha-Seite nur für den Nginx Proxy Manager (Docker-Netze), nicht fürs Internet
    ufw allow from 172.16.0.0/12 to any port 8572 proto tcp >/dev/null && echo "ufw: Port 8572/tcp für Docker/NPM offen"
else
    echo "ufw nicht aktiv – Port $PORT/tcp ggf. in der Firewall des Anbieters freigeben"
fi

echo "== Prüfung"
runuser -u n8discord -- env N8CORD_STATE=/var/lib/n8-discord "$NODEBIN" "$DIR/bridge.js" --check | grep -E "voice|opus|Opus|aes|davey|sharp|DAVE|libsodium|tweetnacl|FEHLT" || true
sleep 2
systemctl --no-pager --lines=8 status n8-discord || true
echo
echo "Fertig. Log ansehen:  journalctl -u n8-discord -f"
echo "Jetzt die App auf dem N8 starten und mit dem QR-Code anmelden."
