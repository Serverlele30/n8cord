import QtQuick 1.1
import "../components"
import "../js/theme.js" as T
import "../js/util.js" as U
import "../js/api.js" as Api
import "../js/store.js" as Store

// Reiter „Mehr“: Konto, Status, Benachrichtigungen, Sprache, Verbindung, Abmelden
Item {
    id: page
    property variant app: null
    property string title: "Mehr"
    property string subtitle: "N8Cord " + appHelper.version
    property bool busy: false
    property variant icons: []
    function action(i) { }
    function hidden() { if (csIn.activeFocus) { if (csIn.closeSoftwareInputPanel) csIn.closeSoftwareInputPanel(); csIn.focus = false; } }
    Timer { id: csFocus; interval: 300; onTriggered: { csIn.forceActiveFocus(); if (csIn.openSoftwareInputPanel) csIn.openSoftwareInputPanel(); } }
    function saveStatusText() {
        if (csIn.closeSoftwareInputPanel) csIn.closeSoftwareInputPanel();
        csIn.focus = false;
        var t = csIn.text.replace(/^\s+|\s+$/g, "");
        Api.call("customstatus", { text: t }, function(ok, d, err) {
            if (!ok) { page.app.toast(err); return; }
            var m = page.app.me, n = {};
            for (var k in m) n[k] = m[k];
            n.cs = d.cs;
            page.app.me = n;
            page.app.toast(d.cs.length ? "Status-Text gesetzt" : "Status-Text entfernt");
        });
    }

    Flickable {
        anchors.fill: parent
        contentHeight: col.height + 20
        clip: true
        Column {
            id: col
            width: parent.width

            // Konto
            Item {
                width: parent.width
                height: 80
                Avatar { id: meAv; x: T.pad; anchors.verticalCenter: parent.verticalCenter; size: 56; key: page.app ? page.app.me.av : ""; name: page.app ? page.app.me.n : "" }
                Rectangle {
                    anchors { right: meAv.right; bottom: meAv.bottom }
                    width: 18; height: 18; radius: 9; smooth: true
                    color: U.statusColor(page.app ? page.app.me.status : "online")
                    border.color: "#000000"; border.width: 3
                }
                Column {
                    anchors { left: meAv.right; leftMargin: 14; right: parent.right; rightMargin: T.pad; verticalCenter: parent.verticalCenter }
                    Text { width: parent.width; text: page.app && page.app.me.n ? page.app.me.n : "Nicht angemeldet"; color: "white"; font.pixelSize: T.fs_title; elide: Text.ElideRight }
                    Text { width: parent.width; text: page.app && page.app.me.u ? "@" + page.app.me.u + (page.app.me.cs ? "  ·  " + page.app.me.cs : "") : ""; color: T.text2; font.pixelSize: T.fs_small; elide: Text.ElideRight }
                }
            }
            MenuRow {
                text: "Status"
                sub: U.statusName(page.app ? page.app.me.status : "online")
                onClicked: {
                    var keys = ["online", "idle", "dnd", "invisible"];
                    page.app.choose("Status", "", ["Online", "Abwesend", "Bitte nicht stören", "Unsichtbar"], function(i) {
                        if (i < 0) return;
                        Api.call("status", { s: keys[i] }, function(ok, d, err) {
                            if (!ok) { page.app.toast(err); return; }
                            var m = page.app.me, n = {};
                            for (var k in m) n[k] = m[k];
                            n.status = d.s;
                            page.app.me = n;
                        });
                    });
                }
            }

            // Eigener Status-Text (Feld bleibt immer bestehen – N8-Regel)
            Item {
                width: parent.width
                height: 58
                Rectangle {
                    id: csBox
                    anchors { left: parent.left; leftMargin: T.pad; right: csBtn.left; rightMargin: 8; verticalCenter: parent.verticalCenter }
                    height: 40; radius: 6; smooth: true
                    color: T.field
                    border.width: 2
                    border.color: csIn.activeFocus ? T.accent : "#9a9a9a"
                    clip: true
                    TextInput {
                        id: csIn
                        anchors { left: parent.left; right: parent.right; margins: 8; verticalCenter: parent.verticalCenter }
                        color: T.fieldText
                        font.pixelSize: T.fs_small + 1
                        maximumLength: 128
                        text: page.app && page.app.me.cs ? page.app.me.cs : ""
                        onAccepted: page.saveStatusText()
                    }
                    Text {
                        anchors { left: parent.left; leftMargin: 8; verticalCenter: parent.verticalCenter }
                        visible: csIn.text === "" && !csIn.activeFocus
                        text: "Status-Text, z. B. „Am N8 unterwegs“"
                        color: T.fieldHint; font.pixelSize: T.fs_small + 1
                    }
                    MouseArea { anchors.fill: parent; visible: !csIn.activeFocus; onClicked: csFocus.start() }
                }
                BelleButton { id: csBtn; anchors { right: parent.right; rightMargin: T.pad; verticalCenter: parent.verticalCenter } width: 70; height: 40; label: "OK"; onClicked: page.saveStatusText() }
                Rectangle { anchors { left: parent.left; right: parent.right; bottom: parent.bottom } height: 1; color: T.separator }
            }
            MenuRow { text: "Mein Profil"; onClicked: { var a = page.app; a.later(function() { a.openProfile(a.me.id, "", a.me.n); }); } }
            MenuRow { text: "Freunde"; onClicked: { var a = page.app; a.later(function() { a.openFriends(); }); } }
            MenuRow { text: "Erwähnungen"; onClicked: { var a = page.app; a.later(function() { a.openMsgList("mentions"); }); } }

            ListHeading { text: "Benachrichtigungen" }
            Toggle { text: "Hinweis bei DMs und Erwähnungen"; sub: "Banner oben, auch wenn die App im Hintergrund läuft"; checked: Store.get("notify"); onToggled: Store.set("notify", value) }
            Toggle { text: "Vibration"; checked: Store.get("vibrate"); onToggled: Store.set("vibrate", value) }

            ListHeading { text: "Sprache" }
            Toggle { text: "Drücken zum Sprechen"; sub: "Sonst schaltet das Mikro bei Stimme von selbst ein"; checked: voice.pushToTalk; onToggled: { voice.pushToTalk = value; Store.set("ptt", value); } }
            Toggle { text: "Echo-Schutz (Lautsprecher)"; sub: "Mikro zu, solange andere sprechen. Mit Kopfhörer abschalten."; checked: voice.halfDuplex; onToggled: { voice.halfDuplex = value; Store.set("half", value); } }
            Item {
                width: parent.width
                height: 56
                Column {
                    anchors { left: parent.left; leftMargin: T.pad; verticalCenter: parent.verticalCenter }
                    Text { text: "Mikro-Empfindlichkeit"; color: T.text; font.pixelSize: T.fs_body }
                    Text { text: voice.sensitivity + " von 10 (höher = leiser reicht)"; color: T.text2; font.pixelSize: T.fs_tiny + 1 }
                }
                Row {
                    anchors { right: parent.right; rightMargin: T.pad; verticalCenter: parent.verticalCenter }
                    spacing: 8
                    BelleButton { width: 48; height: 38; icon: "minus"; onClicked: { voice.sensitivity = voice.sensitivity - 1; Store.set("sens", voice.sensitivity); } }
                    BelleButton { width: 48; height: 38; icon: "plus"; onClicked: { voice.sensitivity = voice.sensitivity + 1; Store.set("sens", voice.sensitivity); } }
                }
                Rectangle { anchors { left: parent.left; right: parent.right; bottom: parent.bottom } height: 1; color: T.separator }
            }

            Item {
                width: parent.width
                height: 56
                Column {
                    anchors { left: parent.left; leftMargin: T.pad; verticalCenter: parent.verticalCenter }
                    Text { text: "Mikro-Verstärkung"; color: T.text; font.pixelSize: T.fs_body }
                    Text { text: voice.micGain + " % (andere hören dich zu leise → höher)"; color: T.text2; font.pixelSize: T.fs_tiny + 1 }
                }
                Row {
                    anchors { right: parent.right; rightMargin: T.pad; verticalCenter: parent.verticalCenter }
                    spacing: 8
                    BelleButton { width: 48; height: 38; icon: "minus"; onClicked: { voice.micGain = voice.micGain - 50; Store.set("micgain", voice.micGain); } }
                    BelleButton { width: 48; height: 38; icon: "plus"; onClicked: { voice.micGain = voice.micGain + 50; Store.set("micgain", voice.micGain); } }
                }
                Rectangle { anchors { left: parent.left; right: parent.right; bottom: parent.bottom } height: 1; color: T.separator }
            }

            ListHeading { text: "Verbindung" }
            MenuRow {
                text: "Server"
                sub: link.status + (page.app && page.app.gwUp ? " · Discord verbunden" : "")
                arrow: false
                onClicked: link.reconnectNow()
            }
            MenuRow { text: "Bilder-Speicher leeren"; arrow: false; onClicked: { img.clearCache(); page.app.toast("Bilder-Speicher geleert"); } }
            MenuRow {
                text: "Abmelden"
                textColor: "#ff7a7a"
                arrow: false
                visible: page.app && page.app.loginState === 1
                onClicked: page.app.choose("Abmelden?", "Das Discord-Token wird auf dem Server gelöscht.", ["Abmelden"], function(i) {
                    if (i !== 0) return;
                    page.app.leaveVoice();
                    Api.call("logout", {}, function(ok) { page.app.loginState = 2; page.app.fillHome({ me: null, guilds: [], dms: [] }); });
                })
            }
            MenuRow { icon: "power"; text: "Beenden"; arrow: false; onClicked: page.app.quitApp() }
            Text {
                x: T.pad
                width: parent.width - 2 * T.pad
                wrapMode: Text.Wrap
                text: "N8Cord " + appHelper.version + " · Protokoll: " + appHelper.dataDir + "/log.txt\nInoffizieller Client – Discord kann Konten mit Drittanbieter-Clients sperren."
                color: T.text3
                font.pixelSize: T.fs_tiny
            }
        }
    }
}
