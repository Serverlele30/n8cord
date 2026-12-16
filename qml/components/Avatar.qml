import QtQuick 1.1
import "../js/theme.js" as T
import "../js/util.js" as U

// Rundes Profilbild vom Server (schon rund ausgeschnitten), solange es lädt: Initialen auf Farbe.
// ring = grüner Ring (spricht gerade)
Item {
    id: av
    property string key: ""
    property string name: ""
    property int size: 40
    property bool ring: false
    property bool square: false      // Server-Symbol: abgerundetes Quadrat statt Kreis
    property string status: ""       // online | idle | dnd | offline – Punkt unten rechts ("" = keiner)
    property color statusBg: "#000000"   // Farbe um den Punkt (Hintergrund der Zeile)
    width: size; height: size

    Rectangle {
        anchors.fill: parent
        radius: av.square ? av.size / 4 : av.size / 2
        smooth: true
        color: U.colorFor(av.name || av.key)
        visible: pic.status !== Image.Ready
        Text {
            anchors.centerIn: parent
            text: U.initials(av.name)
            color: "white"
            font.pixelSize: Math.max(10, av.size * 0.38)
            font.bold: true
        }
    }
    Image {
        id: pic
        anchors.fill: parent
        source: av.key.length ? U.imgUrl(av.key, av.size, av.size, !av.square) : ""
        sourceSize.width: av.size
        sourceSize.height: av.size
        asynchronous: true
        smooth: true
        cache: true
    }
    // Status-Punkt wie bei Discord: grün online, gelb abwesend, rot beschäftigt, grau offline
    Rectangle {
        visible: av.status.length > 0
        property int d: Math.max(10, Math.round(av.size * 0.36))
        width: d; height: d; radius: d / 2
        smooth: true
        x: av.size - d + 2; y: av.size - d + 2
        color: av.statusBg
        Rectangle {
            anchors.centerIn: parent
            width: parent.d - 5; height: width; radius: width / 2
            smooth: true
            color: av.status === "idle" ? "#f0b232" : av.status === "dnd" ? "#f23f43" : av.status === "offline" ? "#80848e" : "#23a55a"
            // Abwesend: Mond (Ausschnitt), Beschäftigt: Strich, Offline: Ring
            Rectangle {
                visible: av.status === "idle"
                width: parent.width * 0.62; height: width; radius: width / 2; smooth: true
                x: -width * 0.12; y: -width * 0.12
                color: av.statusBg
            }
            Rectangle {
                visible: av.status === "dnd"
                anchors.centerIn: parent
                width: parent.width * 0.6; height: Math.max(2, parent.width * 0.2); radius: height / 2
                color: av.statusBg
            }
            Rectangle {
                visible: av.status === "offline"
                anchors.centerIn: parent
                width: parent.width * 0.45; height: width; radius: width / 2; smooth: true
                color: av.statusBg
            }
        }
    }
    Rectangle {
        visible: av.ring
        anchors.centerIn: parent
        width: av.size + 6; height: av.size + 6
        radius: width / 2
        smooth: true
        color: "transparent"
        border.color: T.green
        border.width: 3
    }
}
