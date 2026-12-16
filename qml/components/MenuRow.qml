import QtQuick 1.1
import "../js/theme.js" as T

// Einfache Listenzeile: Symbol, Text, Untertext, Pfeil
Item {
    id: mr
    property string icon: ""
    property string text: ""
    property string sub: ""
    property string textColor: "#ffffff"
    property bool arrow: true
    signal clicked()
    width: parent ? parent.width : 360
    height: sub.length ? 62 : 52
    Rectangle {
        anchors.fill: parent
        visible: ma.pressed
        gradient: Gradient {
            GradientStop { position: 0.0; color: T.pressTop }
            GradientStop { position: 1.0; color: T.pressBottom }
        }
    }
    Image {
        id: ic
        visible: mr.icon.length > 0
        anchors { left: parent.left; leftMargin: T.pad; verticalCenter: parent.verticalCenter }
        source: mr.icon.length ? "../icons/" + mr.icon + ".png" : ""
    }
    Column {
        anchors { left: mr.icon.length ? ic.right : parent.left; leftMargin: T.pad; right: chev.left; rightMargin: 8; verticalCenter: parent.verticalCenter }
        Text { width: parent.width; text: mr.text; color: mr.textColor; font.pixelSize: T.fs_body; elide: Text.ElideRight }
        Text { visible: mr.sub.length > 0; width: parent.width; text: mr.sub; color: T.text2; font.pixelSize: T.fs_tiny + 1; elide: Text.ElideRight }
    }
    Image { id: chev; visible: mr.arrow; anchors { right: parent.right; rightMargin: T.pad; verticalCenter: parent.verticalCenter } source: "../icons/chevron.png" }
    Rectangle { anchors { left: parent.left; right: parent.right; bottom: parent.bottom } height: 1; color: T.separator }
    MouseArea { id: ma; anchors.fill: parent; onClicked: mr.clicked() }
}
