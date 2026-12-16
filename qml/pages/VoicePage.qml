import QtQuick 1.1
import "../components"
import "../js/theme.js" as T
import "../js/store.js" as Store

// Reiter „Sprache“: wer im Kanal ist (grüner Ring = spricht), Mikro, Ton aus, Auflegen,
// Drücken-zum-Sprechen, Lautstärke.
Item {
    id: page
    property variant app: null
    property string title: app && app.inVoice ? (app.vinfo.cn || "Sprachkanal") : "Sprache"
    property string subtitle: app && app.inVoice ? (app.vinfo.gn || "") + " · " + statusText : "nicht verbunden"
    property string statusText: !app ? "" : app.vinfo.status === "verbunden" ? "verbunden (Ende-zu-Ende verschlüsselt)" : app.vinfo.status === "getrennt" ? "getrennt – verbinde neu" : "verbinde …"
    property bool busy: app && app.inVoice && app.vinfo.status !== "verbunden"
    property variant icons: []
    property variant members: app && app.vinfo.members ? app.vinfo.members : []

    function action(i) { }
    function shown() { if (app && app.inVoice) app.refreshVoiceInfo(); }

    EmptyState {
        anchors.centerIn: parent
        visible: !page.app || !page.app.inVoice
        icon: "headset"
        title: "Kein Sprachkanal offen"
        text: "Öffne einen Server und tippe auf einen Sprachkanal (Lautsprecher-Symbol).\nAm besten mit Kopfhörer."
    }

    Item {
        anchors.fill: parent
        visible: page.app && page.app.inVoice

        // Teilnehmer
        GridView {
            id: grid
            anchors { left: parent.left; right: parent.right; top: parent.top; bottom: controls.top; margins: 6 }
            clip: true
            cellWidth: Math.floor(width / 3)
            cellHeight: 104
            model: page.members.length
            delegate: Item {
                property variant p: page.members[index]
                property bool talking: page.app.speakVersion >= 0 && (page.app.speakingMap[p.id] === true || (p.id === page.app.me.id && voice.transmitting))
                width: grid.cellWidth; height: grid.cellHeight
                Avatar { id: pav; anchors { horizontalCenter: parent.horizontalCenter; top: parent.top; topMargin: 10 } size: 58; key: p.av; name: p.n; ring: parent.talking }
                Row {
                    anchors { right: pav.right; bottom: pav.bottom; rightMargin: -4 }
                    Image { visible: !!p.mute && !p.deaf; source: "../icons/mic_small_off.png" }
                    Image { visible: !!p.deaf; source: "../icons/headset_small_off.png" }
                }
                Text {
                    anchors { top: pav.bottom; topMargin: 6; horizontalCenter: parent.horizontalCenter }
                    width: parent.width - 8
                    horizontalAlignment: Text.AlignHCenter
                    text: p.n
                    elide: Text.ElideRight
                    color: parent.talking ? "#ffffff" : T.text2
                    font.pixelSize: T.fs_small
                    font.bold: parent.talking
                }
            }
        }

        Column {
            id: controls
            anchors { left: parent.left; right: parent.right; bottom: parent.bottom; bottomMargin: 8 }
            spacing: 10

            // Pegel: Mikrofon (eigene Stimme) und Lautsprecher
            Row {
                anchors.horizontalCenter: parent.horizontalCenter
                spacing: 8
                Text { text: "Mikro"; color: T.text3; font.pixelSize: T.fs_tiny; width: 40 }
                Rectangle {
                    width: 120; height: 8; radius: 4; color: "#2a2a2a"; anchors.verticalCenter: parent.verticalCenter
                    Rectangle { height: parent.height; radius: 4; width: parent.width * Math.min(1, voice.micLevel / 100); color: voice.transmitting ? T.green : "#777777" }
                }
                Text { text: "Ton"; color: T.text3; font.pixelSize: T.fs_tiny; width: 26 }
                Rectangle {
                    width: 90; height: 8; radius: 4; color: "#2a2a2a"; anchors.verticalCenter: parent.verticalCenter
                    Rectangle { height: parent.height; radius: 4; width: parent.width * Math.min(1, voice.outLevel / 100); color: T.accent }
                }
            }

            // Drücken zum Sprechen
            Rectangle {
                visible: voice.pushToTalk
                anchors.horizontalCenter: parent.horizontalCenter
                width: parent.width - 24; height: 64; radius: 10; smooth: true
                border.color: pttMa.pressed ? "#3fbf75" : "#555555"
                gradient: Gradient {
                    GradientStop { position: 0.0; color: pttMa.pressed ? "#2fa865" : "#4a4a4a" }
                    GradientStop { position: 1.0; color: pttMa.pressed ? "#106b38" : "#1e1e1e" }
                }
                Text { anchors.centerIn: parent; text: pttMa.pressed ? "Sprichst …" : "Gedrückt halten zum Sprechen"; color: "white"; font.pixelSize: T.fs_body + 1 }
                MouseArea {
                    id: pttMa
                    anchors.fill: parent
                    onPressed: voice.talk(true)
                    onReleased: voice.talk(false)
                    onCanceled: voice.talk(false)
                }
            }

            Row {
                anchors.horizontalCenter: parent.horizontalCenter
                spacing: 10
                BelleButton { width: 104; icon: voice.micMuted ? "mic_off" : "mic"; label: voice.micMuted ? "Aus" : "An"; onClicked: page.app.setMute(!voice.micMuted) }
                BelleButton { width: 104; icon: page.app && page.app.vinfo.deaf ? "headset_off" : "headset"; label: page.app && page.app.vinfo.deaf ? "Taub" : "Hören"; onClicked: page.app.setDeaf(!page.app.vinfo.deaf) }
                BelleButton { width: 104; icon: "hangup"; label: page.app && page.app.vinfo.dm ? "Auflegen" : "Raus"; accent: "#c1272b"; onClicked: page.app.leaveVoice() }
            }

            Row {
                anchors.horizontalCenter: parent.horizontalCenter
                spacing: 10
                BelleButton { width: 104; icon: voice.loudspeaker ? "speaker" : "earpiece"; label: voice.loudspeaker ? "Laut" : "Hörer"; onClicked: { voice.loudspeaker = !voice.loudspeaker; Store.set("loud", voice.loudspeaker); } }
                BelleButton { width: 52; icon: "minus"; onClicked: { voice.volume = voice.volume - 20; Store.set("volume", voice.volume); } }
                Text { width: 82; wrapMode: Text.Wrap; horizontalAlignment: Text.AlignHCenter; anchors.verticalCenter: parent.verticalCenter; text: "Lautstärke " + voice.volume + " %"; color: T.text2; font.pixelSize: T.fs_small }
                BelleButton { width: 52; icon: "plus"; onClicked: { voice.volume = voice.volume + 20; Store.set("volume", voice.volume); } }
            }
            Text {
                visible: voice.error.length > 0
                width: parent.width - 24
                anchors.horizontalCenter: parent.horizontalCenter
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.Wrap
                text: voice.error
                color: "#ffad42"
                font.pixelSize: T.fs_small
            }
        }
    }
}
