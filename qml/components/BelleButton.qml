import QtQuick 1.1
import "../js/theme.js" as T

// Belle-Knopf: grauer Verlauf, beim Drücken blau. accent = farbiger Knopf (z. B. rot zum Auflegen)
Rectangle {
    id: btn
    property string label: ""
    property string icon: ""
    property string accent: ""
    property bool enabled2: true
    signal clicked()
    signal pressedChanged2(bool down)
    width: Math.max(90, row.width + 28)
    height: 44
    radius: 6
    smooth: true
    opacity: enabled2 ? 1.0 : 0.45
    border.width: 1
    border.color: ma.pressed ? T.pressBottom : "#555555"
    gradient: Gradient {
        GradientStop { position: 0.0; color: ma.pressed ? T.pressTop : (btn.accent.length ? Qt.lighter(btn.accent, 1.25) : "#4a4a4a") }
        GradientStop { position: 1.0; color: ma.pressed ? T.pressBottom : (btn.accent.length ? btn.accent : "#1e1e1e") }
    }
    Row {
        id: row
        anchors.centerIn: parent
        spacing: 6
        Image { visible: btn.icon.length > 0; source: btn.icon.length ? "../icons/" + btn.icon + ".png" : ""; anchors.verticalCenter: parent.verticalCenter }
        Text { visible: btn.label.length > 0; text: btn.label; color: "white"; font.pixelSize: T.fs_body; anchors.verticalCenter: parent.verticalCenter }
    }
    MouseArea {
        id: ma
        anchors.fill: parent
        enabled: btn.enabled2
        onClicked: btn.clicked()
        onPressedChanged: btn.pressedChanged2(pressed)
    }
}
