import QtQuick 1.1
import "../js/theme.js" as T

// Einstellungs-Zeile mit Belle-Schalter rechts
Item {
    id: tg
    property string text: ""
    property string sub: ""
    property bool checked: false
    signal toggled(bool value)
    width: parent ? parent.width : 360
    height: sub.length ? 64 : 52

    Rectangle {
        anchors.fill: parent
        visible: ma.pressed
        gradient: Gradient {
            GradientStop { position: 0.0; color: T.pressTop }
            GradientStop { position: 1.0; color: T.pressBottom }
        }
    }
    Column {
        anchors { left: parent.left; leftMargin: T.pad; right: sw.left; rightMargin: 10; verticalCenter: parent.verticalCenter }
        Text { width: parent.width; text: tg.text; color: T.text; font.pixelSize: T.fs_body; elide: Text.ElideRight }
        Text { visible: tg.sub.length > 0; width: parent.width; text: tg.sub; color: T.text2; font.pixelSize: T.fs_tiny + 1; wrapMode: Text.WordWrap; maximumLineCount: 2 }
    }
    Rectangle {
        id: sw
        anchors { right: parent.right; rightMargin: T.pad; verticalCenter: parent.verticalCenter }
        width: 54; height: 28; radius: 14; smooth: true
        color: tg.checked ? T.accent : "#3a3a3a"
        border.color: tg.checked ? T.pressBottom : "#555555"
        Rectangle {
            width: 24; height: 24; radius: 12; smooth: true
            y: 2
            x: tg.checked ? parent.width - width - 2 : 2
            color: "#f4f4f4"
            Behavior on x { NumberAnimation { duration: 120 } }
        }
    }
    Rectangle { anchors { left: parent.left; right: parent.right; bottom: parent.bottom } height: 1; color: T.separator }
    MouseArea { id: ma; anchors.fill: parent; onClicked: { tg.checked = !tg.checked; tg.toggled(tg.checked); } }
}
