import QtQuick 1.1
import "../js/theme.js" as T

// Roter Zähler (Erwähnungen) oder weißer Punkt (ungelesen)
Item {
    id: b
    property int count: 0
    property bool dot: false
    width: count > 0 ? Math.max(20, t.paintedWidth + 10) : (dot ? 10 : 0)
    height: count > 0 ? 20 : 10
    visible: count > 0 || dot
    Rectangle {
        anchors.fill: parent
        radius: height / 2
        smooth: true
        color: b.count > 0 ? T.red : "#ffffff"
    }
    Text {
        id: t
        visible: b.count > 0
        anchors.centerIn: parent
        text: b.count > 99 ? "99+" : b.count
        color: "white"
        font.pixelSize: 12
        font.bold: true
    }
}
