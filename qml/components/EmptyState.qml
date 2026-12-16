import QtQuick 1.1
import "../js/theme.js" as T

// Hinweis in der Mitte einer leeren Liste (statt Emoji: Symbolbild)
Column {
    id: es
    property string icon: ""
    property string title: ""
    property string text: ""
    property bool busy: false
    spacing: 8
    width: parent ? parent.width - 60 : 300

    Spinner { visible: es.busy; running: es.busy; anchors.horizontalCenter: parent.horizontalCenter }
    Image {
        visible: es.icon.length > 0 && !es.busy
        anchors.horizontalCenter: parent.horizontalCenter
        source: es.icon.length ? "../icons/" + es.icon + ".png" : ""
        width: 40; height: 40
        smooth: true
    }
    Text {
        visible: es.title.length > 0
        width: parent.width
        horizontalAlignment: Text.AlignHCenter
        wrapMode: Text.WordWrap
        text: es.title
        color: T.text
        font.pixelSize: T.fs_body + 1
        font.weight: Font.DemiBold
    }
    Text {
        visible: es.text.length > 0
        width: parent.width
        horizontalAlignment: Text.AlignHCenter
        wrapMode: Text.WordWrap
        text: es.text
        color: T.text2
        font.pixelSize: T.fs_small + 1
    }
}
