import QtQuick 1.1
import "../js/theme.js" as T

// Grüne Leiste über der Werkzeugleiste, solange ein Sprachkanal offen ist.
// Antippen = Sprach-Reiter, rechts Mikro an/aus und Auflegen.
Item {
    id: vb
    property string channel: ""
    property string server: ""
    property string status: ""
    property bool muted: false
    property bool talking: false
    signal open()
    signal toggleMute()
    signal hangup()
    height: 46

    Rectangle {
        anchors.fill: parent
        gradient: Gradient {
            GradientStop { position: 0.0; color: vb.status === "verbunden" ? "#1f7a45" : "#7a5a1f" }
            GradientStop { position: 1.0; color: vb.status === "verbunden" ? "#0f4a28" : "#4a3510" }
        }
    }
    Rectangle { anchors { left: parent.left; right: parent.right; top: parent.top } height: 1; color: "#3fbf75" }
    MouseArea { anchors.fill: parent; onClicked: vb.open() }

    Rectangle {
        id: dot
        anchors { left: parent.left; leftMargin: 10; verticalCenter: parent.verticalCenter }
        width: 12; height: 12; radius: 6; smooth: true
        color: vb.talking ? "#7dffb0" : "#ffffff"
        opacity: vb.status === "verbunden" ? 1 : 0.5
    }
    Column {
        anchors { left: dot.right; leftMargin: 8; right: muteBtn.left; rightMargin: 6; verticalCenter: parent.verticalCenter }
        Text {
            width: parent.width
            text: vb.status === "verbunden" ? "Sprache verbunden" : (vb.status === "getrennt" ? "Sprache getrennt …" : "Verbinde Sprache …")
            color: "#ffffff"; font.pixelSize: T.fs_small; font.bold: true; elide: Text.ElideRight
        }
        Text { width: parent.width; text: vb.channel + (vb.server.length ? " / " + vb.server : ""); color: "#cfeedd"; font.pixelSize: T.fs_tiny; elide: Text.ElideRight }
    }
    Item {
        id: muteBtn
        anchors { right: hang.left; verticalCenter: parent.verticalCenter }
        width: 50; height: parent.height
        Rectangle { anchors.centerIn: parent; width: 40; height: 36; radius: 6; color: "#000000"; opacity: muteMa.pressed ? 0.4 : 0.0 }
        Image { anchors.centerIn: parent; source: vb.muted ? "../icons/mic_off.png" : "../icons/mic.png" }
        MouseArea { id: muteMa; anchors.fill: parent; onClicked: vb.toggleMute() }
    }
    Item {
        id: hang
        anchors { right: parent.right; rightMargin: 4; verticalCenter: parent.verticalCenter }
        width: 50; height: parent.height
        Rectangle { anchors.centerIn: parent; width: 40; height: 32; radius: 16; smooth: true; color: hangMa.pressed ? "#a12b2e" : T.red }
        Image { anchors.centerIn: parent; source: "../icons/hangup.png" }
        MouseArea { id: hangMa; anchors.fill: parent; onClicked: vb.hangup() }
    }
}
