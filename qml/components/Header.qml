import QtQuick 1.1
import "../js/theme.js" as T

// Belle-Titelleiste: dunkler Verlauf, Titel links in Weiss, darunter klein der Untertitel.
// Rechts dreht sich beim Laden das Aktualisieren-Symbol.
Item {
    id: head
    property string title: ""
    property string subtitle: ""
    property string subtitleColor: ""
    property bool large: false       // im Belle-Stil ohne Wirkung (nur noch fuer die Seiten-API)
    property bool canBack: false
    property variant icons: []
    property bool busy: false

    height: 52

    Rectangle {
        anchors.fill: parent
        gradient: Gradient {
            GradientStop { position: 0.0; color: T.headerTop }
            GradientStop { position: 1.0; color: T.headerBottom }
        }
    }
    Rectangle { anchors { left: parent.left; right: parent.right; bottom: parent.bottom } height: 1; color: "#000000" }

    Column {
        anchors { left: parent.left; right: spin.left; leftMargin: T.pad; rightMargin: 6; verticalCenter: parent.verticalCenter }
        Text {
            width: parent.width
            text: head.title
            elide: Text.ElideRight
            color: T.headerText
            font.pixelSize: head.subtitle.length ? 18 : T.fs_title
        }
        Text {
            width: parent.width
            visible: head.subtitle.length > 0
            text: head.subtitle
            elide: Text.ElideRight
            color: head.subtitleColor.length ? head.subtitleColor : T.headerSecondary
            font.pixelSize: T.fs_tiny + 1
        }
    }

    Image {
        id: spin
        anchors { right: parent.right; rightMargin: T.pad; verticalCenter: parent.verticalCenter }
        source: "../icons/refresh.png"
        width: head.busy ? 20 : 0
        height: 20
        smooth: true
        visible: head.busy
        NumberAnimation on rotation { running: head.busy; from: 0; to: 360; duration: 900; loops: Animation.Infinite }
    }
}
