import QtQuick 1.1
import "../components"
import "../js/theme.js" as T
import "../js/api.js" as Api

// Anmeldung per QR-Code: Der Server holt den Code von Discord, du scannst ihn mit der
// Discord-App am Handy (Profil › QR-Code scannen) und bestätigst dort.
Rectangle {
    id: page
    property variant app: null
    property string qrUrl: ""
    property bool capDone: false
    property bool capQr: false        // Discord verlangt ein Captcha (wartet auf der iPhone-Seite)
    property string altUrl: ""        // Discord-Code für die Discord-App (Ersatzweg)
    property bool showAlt: false
    property string state2: "start"      // start | warte | qr | gescannt | fehler
    property string err: ""
    property string who: ""
    property string whoAv: ""
    color: "#000000"
    MouseArea { anchors.fill: parent }   // nichts durchreichen

    function requestQr() {
        state2 = "warte"; err = ""; qrUrl = ""; altUrl = ""; showAlt = false; capQr = false; capDone = false;
        Api.call("login.qr", {}, function(ok, d, e) { if (!ok) page.failed(e); });
    }
    function scanned(name, av) { who = name; whoAv = av; state2 = "gescannt"; }
    function captchaWait() { capQr = true; showAlt = false; if (qrUrl.length) state2 = "qr"; }
    function checking() { capQr = false; capDone = true; state2 = "warte"; }
    function failed(e) { err = e; state2 = "fehler"; if (tokenMode) tokIn.selectAll(); }
    function reset() { state2 = "start"; qrUrl = ""; altUrl = ""; showAlt = false; capQr = false; capDone = false; err = ""; tokenMode = false; }
    property bool tokenMode: false
    property bool tokenBusy: false
    function showToken() {
        tokenMode = true;
        tokFocus.start();
    }
    function sendToken() {
        var t = tokIn.text.replace(/^\s+|\s+$/g, "");
        if (!t.length) return;
        if (tokIn.closeSoftwareInputPanel) tokIn.closeSoftwareInputPanel();
        tokIn.focus = false;
        tokenBusy = true;
        Api.call("login.token", { t: t }, function(ok, d, e) {
            page.tokenBusy = false;
            if (!ok) { page.failed(e); return; }
            tokIn.text = "";
            page.tokenMode = false;
            page.state2 = "warte";
        });
    }
    Timer { id: tokFocus; interval: 300; onTriggered: { tokIn.forceActiveFocus(); if (tokIn.openSoftwareInputPanel) tokIn.openSoftwareInputPanel(); } }
    onQrUrlChanged: if (qrUrl.length) state2 = "qr"

    Flickable {
        anchors.fill: parent
        contentHeight: col.height + 40
        clip: true
        Column {
            id: col
            x: 20; y: 24
            width: parent.width - 40
            spacing: 14

            Text { width: parent.width; text: "Bei Discord anmelden"; color: "white"; font.pixelSize: 24; font.bold: true }
            Text {
                width: parent.width
                wrapMode: Text.Wrap
                color: T.text2
                font.pixelSize: T.fs_small + 1
                visible: !page.tokenMode
                text: page.capQr
                      ? "Discord verlangt ein Captcha. Es erscheint auf der Seite am iPhone. Seite schon zu? Diesen Code mit der iPhone-Kamera scannen und dort lösen."
                      : page.state2 === "warte" && page.capDone ? "Captcha gelöst – Anmeldung wird geprüft …"
                      : page.showAlt ? "Discord-App am Handy: Profil › QR-Code-Symbol › „QR-Code scannen“, diesen Code scannen und bestätigen."
                      : "Scanne den Code mit der iPhone-Kamera. Auf der Seite „In Discord öffnen“ tippen und in der Discord-App bestätigen. Fragt Discord nach einem Captcha, erscheint es auf derselben Seite."
            }

            Rectangle {
                anchors.horizontalCenter: parent.horizontalCenter
                visible: !page.tokenMode || page.state2 === "fehler" || page.state2 === "warte"
                width: 250; height: page.tokenMode ? 80 : 250
                color: page.state2 === "qr" ? "#ffffff" : "#151515"
                radius: 6
                Image {
                    anchors.centerIn: parent
                    visible: page.state2 === "qr"
                    source: page.showAlt && page.altUrl.length ? page.altUrl : page.qrUrl
                    width: 240; height: 240
                    smooth: false
                }
                Spinner { anchors.centerIn: parent; visible: page.state2 === "warte"; running: visible }
                Column {
                    anchors.centerIn: parent
                    visible: page.state2 === "gescannt"
                    spacing: 10
                    Avatar { anchors.horizontalCenter: parent.horizontalCenter; size: 72; key: page.whoAv; name: page.who }
                    Text { anchors.horizontalCenter: parent.horizontalCenter; text: page.who; color: "white"; font.pixelSize: T.fs_body + 1; font.bold: true }
                    Text { anchors.horizontalCenter: parent.horizontalCenter; text: "Jetzt am Handy bestätigen"; color: T.text2; font.pixelSize: T.fs_small }
                }
                Text {
                    anchors.centerIn: parent
                    width: parent.width - 30
                    visible: page.state2 === "start" || page.state2 === "fehler"
                    horizontalAlignment: Text.AlignHCenter
                    wrapMode: Text.Wrap
                    text: page.state2 === "fehler" ? page.err : "Noch kein Code"
                    color: page.state2 === "fehler" ? "#ffad42" : T.text3
                    font.pixelSize: T.fs_small + 1
                }
            }

            BelleButton {
                anchors.horizontalCenter: parent.horizontalCenter
                width: 250
                visible: !page.tokenMode
                label: page.state2 === "start" ? "QR-Code anzeigen" : "Neuer QR-Code"
                accent: T.blurple
                onClicked: page.requestQr()
            }

            BelleButton {
                anchors.horizontalCenter: parent.horizontalCenter
                width: 250
                visible: !page.tokenMode && page.state2 === "qr" && !page.capQr && page.altUrl.length > 0
                label: page.showAlt ? "Code fürs iPhone zeigen" : "Code für die Discord-App"
                onClicked: page.showAlt = !page.showAlt
            }

            BelleButton {
                anchors.horizontalCenter: parent.horizontalCenter
                width: 250
                visible: !page.tokenMode
                label: "Token eingeben"
                onClicked: page.showToken()
            }

            // Token-Feld (bleibt bestehen, wird nur ein-/ausgeblendet)
            Column {
                width: parent.width
                spacing: 8
                visible: page.tokenMode
                Text { width: parent.width; wrapMode: Text.Wrap; color: T.text2; font.pixelSize: T.fs_small; text: "Token einfügen (Wert hinter „authorization“ aus dem Browser). Es geht verschlüsselt zu deinem Server und wird dort geprüft." }
                Rectangle {
                    width: parent.width; height: 44
                    radius: 6
                    color: T.field
                    border.width: 2
                    border.color: tokIn.activeFocus ? T.accent : "#9a9a9a"
                    clip: true
                    TextInput {
                        id: tokIn
                        anchors { left: parent.left; right: parent.right; margins: 8; verticalCenter: parent.verticalCenter }
                        color: T.fieldText
                        font.pixelSize: T.fs_small
                        echoMode: TextInput.Password
                    }
                    MouseArea { anchors.fill: parent; visible: !tokIn.activeFocus; onClicked: tokFocus.start() }
                }
                BelleButton {
                    anchors.horizontalCenter: parent.horizontalCenter
                    width: 250
                    label: page.tokenBusy ? "prüfe …" : "Anmelden"
                    accent: T.blurple
                    onClicked: if (!page.tokenBusy) page.sendToken()
                }
                BelleButton {
                    anchors.horizontalCenter: parent.horizontalCenter
                    width: 250
                    label: "Doch per QR-Code"
                    onClicked: { if (tokIn.closeSoftwareInputPanel) tokIn.closeSoftwareInputPanel(); tokIn.focus = false; page.tokenMode = false; }
                }
            }

            Text {
                width: parent.width
                wrapMode: Text.Wrap
                color: T.text3
                font.pixelSize: T.fs_tiny + 1
                text: "Das Discord-Token bleibt auf deinem Server.\n\nKlappt der QR-Weg nicht (z. B. Captcha): „Token eingeben“ oder am Server n8discord-token (siehe LIESMICH).\n\nHinweis: Discord erlaubt eigene Clients offiziell nicht; im schlimmsten Fall wird das Konto gesperrt."
            }
        }
    }
}
