import QtQuick 1.1
import "../js/theme.js" as T

// Belle-Listenüberschrift (Kategorie)
Item {
    property string text: ""
    width: parent ? parent.width : 360
    height: 30
    Rectangle {
        anchors.fill: parent
        gradient: Gradient {
            GradientStop { position: 0.0; color: T.listHeadTop }
            GradientStop { position: 1.0; color: T.listHeadBottom }
        }
    }
    Text {
        anchors { left: parent.left; leftMargin: T.pad; right: parent.right; rightMargin: T.pad; verticalCenter: parent.verticalCenter }
        text: parent.text.toUpperCase()
        elide: Text.ElideRight
        color: T.listHeadText
        font.pixelSize: T.fs_tiny + 1
        font.bold: true
    }
}
